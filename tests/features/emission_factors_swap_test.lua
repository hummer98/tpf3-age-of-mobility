-- emission_factors: the booster step swap (swap.lua) and its guard
-- (guard.lua). D-20261214-10 (noise of an industry with pollution control
-- or the boost 1.33 times the aim from build 40459): while the vanilla
-- emissions update runs,
-- getIndustryProductivityInfo answers boostFromRule = false for the
-- industries where only AoM's booster runs, which then get f itself; where
-- the swap cannot work, the factors with the step ratio (the stricter of
-- pollution's and noise's). The plan's U1-U3, U5-U7 (U4 and the recipe's
-- side of U2 and U5 are in industry_upgrades_test.lua).
local T = ...

local wrap = require "hummer_age_of_mobility::/features/emission_factors/wrap.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local swap = require "hummer_age_of_mobility::/features/emission_factors/swap.lua"
local guard = require "hummer_age_of_mobility::/features/emission_factors/guard.lua"

local AOM_E, EMI_E = 900, 901
local UP = "industry_upgrades"

-- 30: pollution control Lv1 alone (f 0.8; with the step ratio 0.4),
-- 31: Lv1 with a vanilla booster of its own (0.8, no swap),
-- 32: nothing, 33: a raw industry's food running without its workers (f 1;
-- 0.5 with the ratio), 34: AoM's boost Lv1 alone (1.75; 0.875)
local FALLBACK = { ["30"] = 0.4, ["31"] = 0.8, ["33"] = 0.5, ["34"] = 0.875 }
local SWAPF = { ["30"] = 0.8, ["33"] = 1, ["34"] = 1.75 }

local function world()
	local w = T.mock.world()
	wrap.reset()
	wrap.useFnImpl, wrap.requireImpl = nil, nil
	T.registry.loadOptions = nil
	factors.SOURCES = { UP }
	w.revs = {}
	api.engine.getRevision = function(e)
		if w.iterating then error("std::exception") end
		return { num = { w.revs[e] or 1, 0, 0 } }
	end
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		if name == factors.AOM_GS then return AOM_E end
		if name == factors.EMISSIONS_GS then return EMI_E end
		return nil
	end }
	w.add(AOM_E, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.state.data end
	end }))
	w.add(EMI_E, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.emissionsState end
	end }))
	w.state.data = { core = {}, f = {}, v = {} }
	w.industry = function(e) w.add(e, "INDUSTRY", {}) end
	w.slice = function(fallback, swapF)
		w.state.data.f[UP] = { emissionFactors = fallback or {}, [factors.SWAP_KEY] = swapF }
		w.state.data.v[UP] = 1
	end
	w.guardRec = function(rec)
		w.state.data.f.emission_factors = { emissionFactors = {}, [factors.GUARD_KEY] = rec }
		w.state.data.v.emission_factors = 1
	end
	-- the engine's answer: producing with a booster step everywhere
	w.orig = function(e) return { producing = true, boostFromRule = true, boostFromPersonCapacity = e == 31 } end
	api.engine.util.industry = { getIndustryProductivityInfo = w.orig }
	for e = 30, 34 do w.industry(e) end
	w.slice(FALLBACK, SWAPF)
	return w
end

-- The 40461 update's industry part as far as these tests need it: the
-- productivity info read through the global api inside the walk (ES
-- 169-170) and a record's third element as ecoFactor (ES 205). Records the
-- function it saw, each answer's boostFromRule and ecoFactor.
-- fail: raises after the walk (a table: while fail.on)
local function vanilla(calls, fail)
	return function(_userParams, state, dt)
		local t = api.engine.util.industry
		local call = { eco = {}, rule = {}, fn = t and t.getIndustryProductivityInfo, state = state }
		calls[#calls + 1] = call
		if dt == 0 then return end
		api.engine.forEachEntityWithComponent(function(e)
			local g = t and t.getIndustryProductivityInfo
			local i = g and g(e) or {}
			call.rule[e] = i.boostFromRule
			local rec = state:get().ecoLevels[e]
			call.eco[e] = rec and rec[3] or 1
		end, "INDUSTRY")
		if fail and (type(fail) ~= "table" or fail.on) then error("vanilla boom") end
		return "done"
	end
end

local function install(calls, fail)
	wrap.useFnImpl = function() return vanilla(calls, fail) end
	wrap.requireImpl = function() error("not needed") end
end

local function real()
	local s = T.mock.engineState()
	s.data = { version = 4, normalizeEmissionsOnProductivity = true, ecoLevels = {} }
	return s
end

-- the fallback's answers in one call: every factor with the step ratio,
-- the engine's boostFromRule
local function isFallback(c, msg)
	-- (nil: no util.industry at all, the vanilla update reads nothing)
	T.truthy(c.rule[30] ~= false, msg)
	T.near(c.eco[30], 0.4, 1e-9, msg)
	T.near(c.eco[33], 0.5, 1e-9, msg)
	T.near(c.eco[34], 0.875, 1e-9, msg)
	T.near(c.eco[31], 0.8, 1e-9, msg)
end

local function swapLines(w)
	return w.logsWith("booster step swap")
end

------------------------------------------------------------------------
-- U1, U2: in place during the vanilla update only; the targets only
------------------------------------------------------------------------

T.test("U1: swapped only while the vanilla update runs, put back after; its result passes on", function()
	local w = world()
	local calls = {}
	install(calls)
	local res = wrap.update(nil, real(), 1)
	T.eq(res, "done")
	T.truthy(calls[1].fn ~= w.orig, "the vanilla update saw another function")
	T.eq(api.engine.util.industry.getIndustryProductivityInfo, w.orig, "put back")
	T.eq(api.engine.util.industry.getIndustryProductivityInfo(30).boostFromRule, true, "the engine's answer outside")
	-- a call of the left function after the update (kept by someone): the
	-- engine's answer, not ours
	T.eq(calls[1].fn(30).boostFromRule, true, "inactive outside the update")
	T.eq(swapLines(w), 0, "no line when it works")
end)

T.test("U1: the vanilla update raises -> put back, the error goes on as it was, the next call swaps again", function()
	local w = world()
	local calls = {}
	local fail = { on = true }
	install(calls, fail)
	local ok, err = pcall(wrap.update, nil, real(), 1)
	T.eq(ok, false)
	T.truthy(tostring(err):find("vanilla boom", 1, true), tostring(err))
	T.eq(api.engine.util.industry.getIndustryProductivityInfo, w.orig)
	T.eq(calls[1].rule[30], false, "swapped while it ran")
	fail.on = false
	wrap.update(nil, real(), 1)
	T.eq(calls[2].rule[30], false, "not given up after the update's own error")
	T.eq(swapLines(w), 0)
end)

T.test("U2: only the targets answer boostFromRule = false and get f (the boost f x B); the others as they were", function()
	world()
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	local c = calls[1]
	T.eq(c.rule[30], false, "pollution control alone")
	T.near(c.eco[30], 0.8, 1e-9, "f itself")
	T.eq(c.rule[33], false, "a raw industry's food without its workers")
	T.eq(c.eco[33], 1, "f 1: vanilla's producing value")
	T.eq(c.rule[34], false, "AoM's boost alone")
	T.near(c.eco[34], 1.75, 1e-9, "f x B")
	T.eq(c.rule[31], true, "a vanilla booster of its own runs: not a target")
	T.near(c.eco[31], 0.8, 1e-9, "its factor as saved")
	T.eq(c.rule[32], true, "no factor")
	T.eq(c.eco[32], 1)
end)

T.test("U2: the other fields of the answer pass as they are (producing, workers)", function()
	local w = world()
	w.orig = function() return { producing = false, boostFromRule = true, boostFromPersonCapacity = true } end
	api.engine.util.industry = { getIndustryProductivityInfo = w.orig }
	local seen
	wrap.useFnImpl = function() return function() seen = api.engine.util.industry.getIndustryProductivityInfo(30) end end
	wrap.update(nil, real(), 1)
	T.eq(seen.producing, false); T.eq(seen.boostFromPersonCapacity, true); T.eq(seen.boostFromRule, false)
end)

------------------------------------------------------------------------
-- U3: the five failures
------------------------------------------------------------------------

-- runs two updates with util.industry as made by mk(w); returns the calls
local function twice(mk)
	local w = world()
	mk(w)
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	wrap.update(nil, real(), 1)
	return w, calls
end

T.test("U3: the assignment raises -> no swap in this Lua state, the factors with the ratio, one line", function()
	local sets = 0
	local w, calls = twice(function(w)
		api.engine.util.industry = setmetatable({}, {
			__index = function(_, k) if k == "getIndustryProductivityInfo" then return w.orig end end,
			__newindex = function() sets = sets + 1; error("read-only") end,
		})
	end)
	isFallback(calls[1], "first call"); isFallback(calls[2], "second call")
	T.eq(swapLines(w), 1)
	T.eq(w.logsWith("read-only"), 1, "why")
	T.eq(w.logsWith(" ERROR "), 0)
	T.eq(sets, 2, "the assignment and the put-back try, then never again")
end)

T.test("U3: no api.engine.util.industry (or no function there) -> the factors with the ratio, one line", function()
	local w, calls = twice(function() api.engine.util.industry = nil end)
	isFallback(calls[1]); isFallback(calls[2])
	T.eq(swapLines(w), 1)
	w, calls = twice(function() api.engine.util.industry = {} end)
	isFallback(calls[2])
	T.eq(swapLines(w), 1)
end)

T.test("U3: reading it back raises -> put back, the factors with the ratio, one line", function()
	local slot
	local w, calls = twice(function(w)
		slot = w.orig
		api.engine.util.industry = setmetatable({}, {
			__index = function(_, k)
				if k ~= "getIndustryProductivityInfo" then return nil end
				if slot ~= w.orig then error("cannot read it back") end
				return slot
			end,
			__newindex = function(_, _k, v) slot = v end,
		})
	end)
	T.eq(slot, w.orig, "the original put back")
	isFallback(calls[1]); isFallback(calls[2])
	T.eq(swapLines(w), 1)
	T.eq(w.logsWith("cannot read it back"), 1)
end)

T.test("U3: the assignment does not stick (ignored, or read back as something else) -> the ratio, one line", function()
	-- ignored
	local w, calls = twice(function(w)
		api.engine.util.industry = setmetatable({}, {
			__index = function(_, k) if k == "getIndustryProductivityInfo" then return w.orig end end,
			__newindex = function() end,
		})
	end)
	isFallback(calls[1]); isFallback(calls[2])
	T.eq(swapLines(w), 1)
	T.eq(w.logsWith("did not stick"), 1)
	-- each read a new wrapper (a binding's proxy): never equal; ours goes
	-- out again
	local slot
	w, calls = twice(function(w)
		slot = w.orig
		api.engine.util.industry = setmetatable({}, {
			__index = function(_, k)
				if k ~= "getIndustryProductivityInfo" then return nil end
				local cur = slot
				return function(...) return cur(...) end
			end,
			__newindex = function(_, _k, v) slot = v end,
		})
	end)
	T.eq(slot(30).boostFromRule, true, "the engine's answer put back")
	isFallback(calls[2])
	T.eq(swapLines(w), 1)
end)

T.test("U3: the put-back fails -> the left function answers as the engine, no swap again, no nesting, one line", function()
	local sets, inner = 0, nil
	local w, calls = twice(function(w)
		inner = { getIndustryProductivityInfo = w.orig }
		api.engine.util.industry = setmetatable({}, {
			__index = inner,
			__newindex = function(_, k, v)
				sets = sets + 1
				if sets == 2 then error("locked") end
				inner[k] = v
			end,
		})
	end)
	T.eq(calls[1].rule[30], false, "the first update ran swapped")
	T.near(calls[1].eco[30], 0.8, 1e-9)
	isFallback(calls[2], "then the ratio")
	T.eq(sets, 2, "no swap after the failed put-back: no wrapper around ours")
	T.truthy(inner.getIndustryProductivityInfo ~= w.orig, "ours is still there")
	T.eq(inner.getIndustryProductivityInfo(30).boostFromRule, true, "and answers as the engine")
	T.eq(swapLines(w), 1)
	T.eq(w.logsWith("locked"), 1)
end)

T.test("U3: a function of ours found in place (another copy of the module left it) is not wrapped again", function()
	local w = world()
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	-- a put-back that silently kept ours: the next swap reads ours as orig
	local left = calls[1].fn
	api.engine.util.industry.getIndustryProductivityInfo = left
	wrap.update(nil, real(), 1)
	isFallback(calls[2])
	T.eq(api.engine.util.industry.getIndustryProductivityInfo, left, "not wrapped once more")
	T.eq(swapLines(w), 1)
end)

T.test("U3: an answer whose fields cannot be read is passed on as it is", function()
	local w = world()
	local odd = setmetatable({}, { __index = function() error("userdata field") end })
	w.orig = function(e) if e == 30 then return odd end return { producing = true, boostFromRule = true } end
	api.engine.util.industry = { getIndustryProductivityInfo = w.orig }
	local seen
	wrap.useFnImpl = function() return function() seen = api.engine.util.industry.getIndustryProductivityInfo(30) end end
	wrap.update(nil, real(), 1)
	T.eq(seen, odd)
	T.eq(swap.status().unreadable, 1)
end)

------------------------------------------------------------------------
-- U7: off, paused, the guard's flag; the read-only view
------------------------------------------------------------------------

T.test("U7: feature off or paused (dt 0) -> not swapped", function()
	local w = world()
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 0)
	T.eq(calls[1].fn, w.orig, "paused")
	w.modParams = { emission_factors = 1 }
	wrap.reset(); install(calls)
	wrap.update(nil, real(), 1)
	T.eq(calls[2].fn, w.orig, "switched off")
	T.eq(calls[2].rule[30], true)
end)

T.test("the guard's flag in the saved table: no swap, the factors with the ratio, no failure line", function()
	local w = world()
	w.guardRec({ formula = guard.FORMULA, off = true, why = "test", offMonth = 3 })
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	T.eq(calls[1].fn, w.orig)
	isFallback(calls[1])
	T.eq(swapLines(w), 0)
end)

T.test("no targets: nothing swapped (and the factors as saved)", function()
	local w = world()
	w.slice({ ["31"] = 0.8 }, nil)
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	T.eq(calls[1].fn, w.orig)
	T.near(calls[1].eco[31], 0.8, 1e-9)
end)

T.test("U7: inspect: the guard's record, the targets, this Lua state's swaps; read only", function()
	local w = world()
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	w.guardRec({ formula = guard.FORMULA, streak = 1, month = 7, last = { month = 7, counted = 2, off = 1 } })
	local before = T.mock.deepcopy(w.state.data)
	local r = swap.inspect()
	T.eq(r.off, false)
	T.eq(r.streak, 1)
	T.eq(r.last.counted, 2)
	T.eq(r.targets, 3)
	T.eq(r.state.swaps, 1)
	T.eq(r.state.replaced, 3, "30, 33, 34")
	T.eq(r.state.broken, nil)
	T.eq(r.tolerance, guard.TOL)
	T.eq(T.mock.deepcopy(w.state.data).f.emission_factors.swapGuard.streak, before.f.emission_factors.swapGuard.streak)
	w.guardRec({ formula = guard.FORMULA, off = true, why = "noise 31.6 not 15.8", offMonth = 9 })
	r = swap.inspect()
	T.eq(r.off, true); T.eq(r.why, "noise 31.6 not 15.8"); T.eq(r.offMonth, 9)
	T.eq(r.formula, guard.FORMULA); T.eq(r.staleRecord, nil); T.eq(r.guardFormula, guard.FORMULA)
	-- a record of another formula (none: before the mark) counts as none
	w.guardRec({ off = true, why = "old copy", offMonth = 9 })
	r = swap.inspect()
	T.eq(r.off, false); T.eq(r.why, nil); T.eq(r.staleRecord, true)
	-- the saved table unreadable
	api.engine.system.gameScriptSystem.getEntityForGameScript = function() error("boom") end
	r = swap.inspect()
	T.truthy(r.unreadable)
end)

------------------------------------------------------------------------
-- U6: the guard
------------------------------------------------------------------------

local function stages(list)
	local out = {}
	for i, s in ipairs(list) do
		local n, p = s:match("^([%d%.]+)/([%d%.]+)$")
		out[i] = { noise = tonumber(n), pollution = tonumber(p) }
	end
	return out
end
-- bricks_works.con.lua's emissionConfig: the works and its field
local B40461 = stages({ "2/10", "20/250", "40/375", "60/500" })
local B40444 = stages({ "2/10", "20/250", "40/500", "60/750" })
local FIELD0 = stages({ "0/0", "0/0", "0/0", "0/0" })
local RUN = { producing = true, boostFromRule = true, boostFromPersonCapacity = false }

T.test("U6: predict on 40464's formula: the bricks works (weight 0.99214, Lv1 0.8)", function()
	local p = guard.predict({ B40461, FIELD0 }, RUN, false, 0.99214, 0.8, 1)
	-- the step on the level (index 2 / 3), the weight on the output
	T.near(p.effP, 250 * 0.99214 * 0.8, 1e-9); T.near(p.effQ, 20 * 0.99214 * 0.8, 1e-9)
	T.near(p.notP, 375 * 0.99214 * 0.8, 1e-9); T.near(p.notQ, 40 * 0.99214 * 0.8, 1e-9)
	T.eq(p.idxEff, 2); T.eq(p.idxNot, 3)
	T.eq(guard.judge(p.effP, p.effQ, p), "ok")
	T.eq(guard.judge(p.notP, p.notQ, p), "off", "the swap had no effect")
	-- 196.98195 / 15.77365, measured with the swap on 40461 (weight on the
	-- index; E-20261214-pc-tier-spike), is within TOL of 40464's forecast
	T.eq(guard.judge(196.98195, 15.77365, p), "ok")
	-- the factors with the ratio (min 0.5 -> 0.4) are not that shape
	T.eq(guard.judge(p.notP / 2, p.notQ / 2, p), "ok")
	-- the mission factor scales both
	local p2 = guard.predict({ B40461 }, RUN, false, 1, 0.8, 0.5)
	T.near(p2.effP, 100, 1e-9); T.near(p2.notQ, 16, 1e-9)
end)

T.test("U6: predict on 40444's values (250/500, 20/40; no weight there): told apart", function()
	local p = guard.predict({ B40444, FIELD0 }, RUN, false, 1, 0.8, 1)
	T.near(p.effP, 200, 1e-9); T.near(p.effQ, 16, 1e-9)
	T.near(p.notP, 400, 1e-9); T.near(p.notQ, 32, 1e-9)
	T.eq(guard.judge(200, 16, p), "ok")
	T.eq(guard.judge(400, 32, p), "off")
	-- with the workers: 500/750 and 40/60
	local pw = guard.predict({ B40444 }, { producing = true, boostFromRule = true, boostFromPersonCapacity = true }, false, 1, 0.5, 1)
	T.near(pw.effP, 250, 1e-9); T.near(pw.notP, 375, 1e-9)
	T.eq(guard.judge(375, 30, pw), "off")
end)

T.test("U6: judge: not told apart (idle, no booster step, both within 10%), a value off but nearer the right shape", function()
	T.eq(guard.judge(10, 2, guard.predict({ B40461 }, { producing = false, boostFromRule = true }, false, 1, 0.8, 1)), "same", "idle")
	T.eq(guard.judge(200, 16, guard.predict({ B40461 }, { producing = true, boostFromRule = false }, false, 1, 0.8, 1)), "same", "the engine's own step gone")
	T.eq(guard.judge(1, 1, guard.predict({ stages({ "1/100", "1/100", "1/105", "1/108" }) }, RUN, false, 1, 1, 1)), "same", "within 10%")
	local p = guard.predict({ B40461 }, RUN, false, 1, 0.8, 1)
	T.eq(guard.judge(p.effP * 1.15, p.effQ, p), "ok", "15% off, nearer the swapped shape")
	T.eq(guard.judge(p.effP, p.effQ * 1.6, p), "off", "noise nearer the step")
	T.eq(guard.judge(nil, nil, p), "unreadable")
	T.eq(guard.judge(1, 1, nil), "unreadable")
end)

-- an industry of weight 0.5 (half the default productivity): levels idle
-- 10 / producing 100 / boosted 150, producing with AoM's booster
local W5 = stages({ "1/10", "10/100", "20/150" })

T.test("U6: 40464: the weight on the output, not the index (w 0.5): swapped ok, unswapped off", function()
	local p = guard.predict({ W5 }, RUN, false, 0.5, 0.8, 1)
	T.eq(p.idxEff, 2); T.eq(p.idxNot, 3)
	T.near(p.effP, 100 * 0.5 * 0.8, 1e-9); T.near(p.effQ, 10 * 0.5 * 0.8, 1e-9)
	T.near(p.notP, 150 * 0.5 * 0.8, 1e-9); T.near(p.notQ, 20 * 0.5 * 0.8, 1e-9)
	-- (a) the swap working on 40464: level 2, x w x f x mef (40459-40462's
	-- copy forecast index 1 / 1.5 here, 8 / 44, and called it off)
	T.eq(guard.judge(100 * 0.5 * 0.8, 10 * 0.5 * 0.8, p), "ok")
	-- with the mission factor too
	local pm = guard.predict({ W5 }, RUN, false, 0.5, 0.8, 0.5)
	T.eq(guard.judge(100 * 0.5 * 0.8 * 0.5, 10 * 0.5 * 0.8 * 0.5, pm), "ok")
	-- (b) the swap not working: level 3, x w x f
	T.eq(guard.judge(150 * 0.5 * 0.8, 20 * 0.5 * 0.8, p), "off")
end)

T.test("U6: 40464: weight 1 reads as before; full, idle and unreadable as before", function()
	-- (c) weight 1: the 40444 / 40461 values of the tests above
	local p = guard.predict({ B40444 }, RUN, false, 1, 0.8, 1)
	T.near(p.effP, 200, 1e-9); T.near(p.notQ, 32, 1e-9)
	T.eq(guard.judge(200, 16, p), "ok"); T.eq(guard.judge(400, 32, p), "off")
	-- (d) full output stocks: the index halved, the weight still on the output
	local pf = guard.predict({ W5 }, RUN, true, 0.5, 1, 1)
	T.eq(pf.idxEff, 1); T.eq(pf.idxNot, 1.5)
	T.near(pf.effP, 10 * 0.5, 1e-9); T.near(pf.notP, 55 * 0.5, 1e-9)
	-- idle: both forecasts the same, not told apart
	T.eq(guard.judge(5, 0.5, guard.predict({ W5 }, { producing = false, boostFromRule = true }, false, 0.5, 1, 1)), "same")
	T.eq(guard.judge(nil, nil, p), "unreadable")
	T.eq(guard.predict({}, RUN, false, 0.5, 1, 1), nil)
end)

T.test("U6: at: vanilla's index (clamped start, lerp by the fraction, below 1 lerps from the first)", function()
	local n, p = guard.at(B40461, 2.5)
	T.near(p, 312.5, 1e-9); T.near(n, 30, 1e-9)
	n, p = guard.at(B40461, 4.4)
	T.eq(p, 500); T.eq(n, 60)
	n, p = guard.at(B40461, 0.91)
	T.near(p, 10 + 240 * 0.91, 1e-9, "research.md 2.1: idx below 1 keeps its fraction")
	T.eq(guard.at({}, 2), nil)
	T.eq(guard.at({ { noise = 1 } }, 1), nil, "no pollution")
end)

-- one month's results for check, verdicts in order
local function results(...)
	local out = {}
	for i, v in ipairs({ ... }) do out[i] = { e = 29 + i, verdict = v, p = 1, q = 1 } end
	return out
end

T.test("U6: check: two months off in a row -> off; one, or one between ok months, or none counted -> not", function()
	local rec, fell = guard.check(nil, results("off"), 1)
	T.eq(rec.streak, 1); T.eq(fell, false); T.eq(rec.off, nil)
	rec, fell = guard.check(rec, results("ok", "off"), 2)
	T.eq(fell, true); T.eq(rec.off, true); T.eq(rec.offMonth, 2)
	T.truthy(type(rec.why) == "string" and rec.why ~= "")
	-- once off, it stays (the caller checks no more)
	local again
	again, fell = guard.check(rec, results("ok"), 3)
	T.eq(again.off, true); T.eq(fell, false)
	-- off, ok, off
	rec = guard.check(nil, results("off"), 1)
	rec = guard.check(rec, results("ok"), 2)
	rec, fell = guard.check(rec, results("off"), 3)
	T.eq(rec.streak, 1); T.eq(fell, false)
	-- no targets, full, not told apart, unreadable: never counted
	for _, v in ipairs({ "full", "same", "unreadable" }) do
		rec = guard.check(nil, results(v), 1)
		rec, fell = guard.check(rec, results(v), 2)
		T.eq(rec.off, nil, v); T.eq(fell, false, v); T.eq(rec.streak, 0, v)
	end
	rec = guard.check(nil, {}, 1)
	rec, fell = guard.check(rec, {}, 2)
	T.eq(rec.off, nil); T.eq(rec.last.counted, 0)
	-- off, then a month with nothing counted: the run is broken
	rec = guard.check(nil, results("off"), 1)
	rec = guard.check(rec, results("full"), 2)
	rec, fell = guard.check(rec, results("off"), 3)
	T.eq(fell, false)
	-- the record keeps the last compared values (a few industries)
	local many = {}
	for i = 1, 20 do many[i] = { e = i, verdict = "ok", p = i, q = i } end
	rec = guard.check(nil, many, 4)
	T.eq(rec.last.counted, 20); T.eq(#rec.last.industries, guard.KEEP)
end)

T.test("U6: check: the record carries the formula; one of another formula starts over (off and streak dropped)", function()
	local rec = guard.check(nil, results("ok"), 1)
	T.eq(rec.formula, guard.FORMULA)
	-- (e) no formula (before the mark): its off is not carried on
	local old = { off = true, why = "stale", offMonth = 1, streak = 2, month = 1 }
	T.eq(guard.current(old), nil); T.eq(guard.stale(old), true)
	rec = guard.check(old, results("ok"), 2)
	T.eq(rec.off, nil); T.eq(rec.why, nil); T.eq(rec.streak, 0); T.eq(rec.formula, guard.FORMULA)
	-- nor its streak
	rec = guard.check({ streak = 1, month = 1 }, results("off"), 2)
	T.eq(rec.streak, 1); T.eq(rec.off, nil)
	rec = guard.check({ formula = guard.FORMULA - 1, off = true, streak = 2 }, results("off"), 2)
	T.eq(rec.off, nil); T.eq(rec.streak, 1)
	-- the same formula: off stays
	local cur = { formula = guard.FORMULA, off = true, why = "now", offMonth = 1, streak = 2 }
	T.eq(guard.current(cur), cur); T.eq(guard.stale(cur), false)
	rec = guard.check(cur, results("ok"), 2)
	T.eq(rec.off, true); T.eq(rec.why, "now")
	T.eq(guard.stale(nil), false); T.eq(guard.current(nil), nil)
end)

------------------------------------------------------------------------
-- U6 through the game script: the monthly look, its line, the factors
------------------------------------------------------------------------

-- industry 30 as the engine shows it: one emitting subconstruction with
-- the bricks works' 40461 levels, an output stock (count out of 400),
-- one production rule (consumptionFactor 0.58: weight 1)
local function engineIndustry(w, emitted)
	local isu = { getStockListSizeFactor = function(sl)
		local sum, n = 0, 0
		for i = 1, #sl.rules do
			local r = sl.rules[i]
			if not r.booster then sum, n = sum + r.consumptionFactor, n + 1 end
		end
		return n == 0 and 1 or sum / n
	end }
	w.modules["/game_mechanics/industries/industry_spawn_util.tl"] = isu
	w.modules["/game_mechanics/emission/emission_metadata.tl"] = { subconstructionInstance = {
		get = function(md) return md.emissions end } }
	api.res.getBaseConfig = function() return { economyId = 1, advancedOptions = { missionEmissionsScriptFactor = 1 } } end
	api.res.economyRep = { find = function() return 1 end, get = function() return { defaultIndustryProductivity = 0.58 } end }
	api.type.enum.StockListType = { OutputStock = "OUT", InputStock = "IN" }
	w.add(30, "STOCK_LIST", { stocks = T.mock.userdata({ { type = "OUT", capacity = 400 } }),
		rules = T.mock.userdata({ { booster = false, consumptionFactor = 0.58 }, { booster = true, boostFactor = 0.011 } }) })
	w.out = 100
	api.engine.system.simEntityAtStockSystem = { getStockCount = function() return w.out end }
	api.engine.system.streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e)
		return e == 30 and 60 or nil
	end }
	w.add(60, "CONSTRUCTION", { subconstructions = T.mock.userdata({ 61 }) })
	w.add(61, "SUBCONSTRUCTION", { metadata = { emissions = B40461 } })
	w.emit = { pollutionPower = 0, noisePower = 0 }
	w.add(61, "EMISSION_EMITTER", setmetatable({}, { __index = function(_, k) return w.emit[k] end }))
	w.emit.pollutionPower, w.emit.noisePower = emitted[1], emitted[2]
	-- only 30 is a target here
	w.slice({ ["30"] = 0.4 }, { ["30"] = 0.8 })
end

local SWAPPED, UNSWAPPED = { 200, 16 }, { 300, 32 }

local function month(w, m)
	w.gameTime = m * 100
	T.worker("emission_factors", w).update(nil, w.state, 1)
end

T.test("U6: the game script: the step shape two months -> the flag, one line (not ERROR), the factors with the ratio", function()
	local w = world()
	engineIndustry(w, UNSWAPPED)
	month(w, 0)
	local g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.streak, 1); T.eq(g.off, nil)
	T.eq(g.last.industries[1].verdict, "off")
	T.near(g.last.industries[1].effP, 200, 1e-9); T.near(g.last.industries[1].notQ, 32, 1e-9)
	month(w, 1)
	g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, true); T.eq(g.offMonth, 1)
	T.eq(w.logsWith("booster step"), 1)
	T.eq(w.logsWith(" ERROR"), 0)
	month(w, 2)
	T.eq(w.logsWith("booster step"), 1, "one line")
	-- the update now hands the factors with the ratio, without a swap
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	T.eq(calls[1].rule[30], true)
	T.near(calls[1].eco[30], 0.4, 1e-9)
end)

T.test("U6: the game script: the swapped shape, full stocks, one month off, no targets -> no flag", function()
	local w = world()
	engineIndustry(w, SWAPPED)
	for m = 0, 3 do month(w, m) end
	local g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.streak, 0); T.eq(g.last.counted, 1)
	-- full: not counted
	w.out = 400
	w.emit.pollutionPower, w.emit.noisePower = 999, 999
	month(w, 4); month(w, 5)
	g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.last.full, 1); T.eq(g.last.counted, 0)
	-- one month only
	w.out = 100
	w.emit.pollutionPower, w.emit.noisePower = UNSWAPPED[1], UNSWAPPED[2]
	month(w, 6)
	w.emit.pollutionPower, w.emit.noisePower = SWAPPED[1], SWAPPED[2]
	month(w, 7)
	w.emit.pollutionPower, w.emit.noisePower = UNSWAPPED[1], UNSWAPPED[2]
	month(w, 8)
	g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.streak, 1)
	-- no targets
	w.slice({ ["30"] = 0.4 }, nil)
	month(w, 9); month(w, 10)
	g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.last.targets, 0)
	T.eq(w.logsWith("booster step"), 0)
end)

T.test("U6: the game script: weight 0.5 on 40464 -> the swapped shape is ok, no flag", function()
	local w = world()
	-- consumptionFactor 0.29 / defaultIndustryProductivity 0.58: weight 0.5
	engineIndustry(w, { 250 * 0.5 * 0.8, 20 * 0.5 * 0.8 })
	w.components[30].STOCK_LIST.rules = T.mock.userdata({ { booster = false, consumptionFactor = 0.29 } })
	for m = 0, 3 do month(w, m) end
	local g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.streak, 0); T.eq(g.last.ok, 1); T.eq(g.formula, guard.FORMULA)
	T.near(g.last.industries[1].effP, 100, 1e-9); T.near(g.last.industries[1].notQ, 16, 1e-9)
	-- the step shape at that weight: off two months in a row
	w.emit.pollutionPower, w.emit.noisePower = 375 * 0.5 * 0.8, 40 * 0.5 * 0.8
	month(w, 4); month(w, 5)
	g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, true)
end)

T.test("U6: the game script: an off of another formula is dropped (one line), not read as off, then looked at again", function()
	local w = world()
	engineIndustry(w, SWAPPED)
	w.state.data.f.emission_factors = { emissionFactors = {},
		[factors.GUARD_KEY] = { off = true, why = "stale copy", offMonth = 0, streak = 2, month = 0 } }
	w.state.data.v.emission_factors = 1
	-- every Lua state: not off, the swap is used
	local calls = {}
	install(calls)
	wrap.update(nil, real(), 1)
	T.eq(calls[1].rule[30], false, "swapped")
	T.near(calls[1].eco[30], 0.8, 1e-9)
	-- the game script drops it, once
	month(w, 1)
	local g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.formula, guard.FORMULA); T.eq(g.off, nil); T.eq(g.why, nil); T.eq(g.streak, 0)
	T.eq(w.logsWith("record of another emission formula"), 1)
	T.eq(w.logsWith(" ERROR"), 0)
	month(w, 2); month(w, 3)
	T.eq(w.logsWith("record of another emission formula"), 1, "one line")
	T.eq(w.state.data.f.emission_factors[factors.GUARD_KEY].off, nil)
end)

T.test("U6: the game script: no industry_spawn_util (stable 40444) -> weight 1; unreadable parts are not counted", function()
	local w = world()
	engineIndustry(w, { 400, 32 })
	w.state.data.f[UP].emissionFactors["30"] = 0.4
	-- 40444's levels and no weight module
	w.components[61].SUBCONSTRUCTION = { metadata = { emissions = B40444 } }
	w.modules["/game_mechanics/industries/industry_spawn_util.tl"] = nil
	-- a production rule that would give weight 2 if the module were there
	w.components[30].STOCK_LIST.rules = T.mock.userdata({ { booster = false, consumptionFactor = 1.16 } })
	month(w, 0); month(w, 1)
	local g = w.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, true, "400 / 32 is 40444's step 3 x 0.8")
	T.near(g.last.industries[1].effP, 200, 1e-9)
	-- the metadata unreadable: not counted
	local w2 = world()
	engineIndustry(w2, UNSWAPPED)
	w2.modules["/game_mechanics/emission/emission_metadata.tl"] = nil
	month(w2, 0); month(w2, 1)
	g = w2.state.data.f.emission_factors[factors.GUARD_KEY]
	T.eq(g.off, nil); T.eq(g.last.unreadable, 1)
end)

------------------------------------------------------------------------
-- D1: the documents and comments say how it works now
------------------------------------------------------------------------

local function read(path)
	local fh = assert(io.open(T.root .. "/" .. path, "r"))
	local s = fh:read("*a")
	fh:close()
	return s
end

T.test("D1: no old example of the step taken back by 250 -> 500 / x0.4; the swap, the guard and the read named", function()
	local up = read("docs/industry_upgrades_ingame.md")
	T.eq(up:find("500 × 0.4", 1, true), nil, "industry_upgrades_ingame.md 5")
	T.eq(up:find("（例 250 → 500）", 1, true), nil, "industry_upgrades_ingame.md, the outline")
	T.truthy(up:find("swapFactors", 1, true))
	T.eq(read("content/features/industry_upgrades/recipe.lua"):find("e.g. 250 -> 500", 1, true), nil, "recipe.lua's head")
	local ef = read("docs/emission_factors_ingame.md")
	for _, name in ipairs({ "swap.lua\").inspect()", "swapFactors", "swapGuard", "booster step swap not used in this Lua state",
		"booster step swap given up for this save" }) do
		T.truthy(ef:find(name, 1, true), name)
	end
end)
