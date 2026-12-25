-- The booster step swap (D-20261214-10). Any running booster lifts the
-- vanilla emission index one step (emissions.script.tl 172-182, build
-- 40461: producing and boostFromRule -> +1); AoM's pollution control and
-- output boost run boosters of their own, whose step the mod does not want
-- (the level's factor is against producing without a booster). Up to now
-- the factor took the step back out by a ratio of the levels, but from
-- build 40459 the step lifts pollution x1.5 and noise x2 (the industries'
-- emissionConfig), and one factor scales both (ES 139-140): noise stayed
-- 1.33 times the aim (D-20261214-10). So, while the vanilla update runs (and only
-- then), api.engine.util.industry.getIndustryProductivityInfo answers
-- boostFromRule = false for the industries where only AoM's booster runs
-- (factors.SWAP_KEY), which get their f itself: the vanilla update computes
-- the rest as it is (D-20261116-49), on any build that reads the function
-- through the global api per call (ES 169-170; 40444 153-154).
-- It goes in right before the call and out right after, also when the
-- update raises (the error goes on). Where it cannot be made to work
-- (util.industry missing, the assignment raising or not read back, the
-- put-back failing), this Lua state never swaps again and the update gets
-- the factors with the step ratio (M.KEY's), with one line in the log.
-- That it works is checked by its result too (guard.lua, monthly).
local logs = require "hummer_age_of_mobility::/core/log.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"

local M = {}

M.ID = "emission_factors"

-- per Lua state (the update runs in whichever worker the engine picks):
-- broken (why it never swaps here again), ours (the function last put in,
-- to tell it from the engine's), counts for inspect
local st = {}

function M.reset()
	st = {}
end

-- this Lua state's counts: swaps (updates run swapped), replaced (answers
-- changed), unreadable (answers passed on unread), broken, lastAt (os.time)
function M.status()
	return { swaps = st.swaps or 0, replaced = st.replaced or 0, unreadable = st.unreadable or 0,
		broken = st.broken, lastAt = st.lastAt }
end

local function fail(why)
	if st.broken then return end
	st.broken = tostring(why)
	logs.say(M.ID .. ": WARNING booster step swap not used in this Lua state: " .. st.broken ..
		" (the factors with the step ratio from now on)")
end

-- puts orig back; whether it is there afterwards
local function putBack(t, orig)
	local ok, now = pcall(function()
		t.getIndustryProductivityInfo = orig
		return t.getIndustryProductivityInfo
	end)
	return ok and now == orig, ok and "read back as something else" or tostring(now)
end

-- Puts our function in. Returns the function that takes it out again, or
-- nil (fail has been called).
local function swapIn(targets)
	local okT, t = pcall(function() return api.engine.util.industry end)
	if not okT or t == nil then fail("no api.engine.util.industry" .. (okT and "" or (": " .. tostring(t)))); return nil end
	local okO, orig = pcall(function() return t.getIndustryProductivityInfo end)
	if not okO or orig == nil then fail("no getIndustryProductivityInfo" .. (okO and "" or (": " .. tostring(orig)))); return nil end
	-- ours still there (a put-back that did not hold): wrapping it again
	-- would nest one more each update
	if orig == st.ours then fail("our function is still in place"); return nil end
	-- active only during the update: a function of ours left in place (a
	-- failed put-back) answers as the engine does
	local active = true
	local ours = function(e, ...)
		local info = orig(e, ...)
		if not active or not targets[e] then return info end
		local ok, out = pcall(function()
			return { producing = info.producing, boostFromRule = false,
				boostFromPersonCapacity = info.boostFromPersonCapacity }
		end)
		if not ok then
			st.unreadable = (st.unreadable or 0) + 1
			return info
		end
		st.replaced = (st.replaced or 0) + 1
		return out
	end
	local okSet, err = pcall(function() t.getIndustryProductivityInfo = ours end)
	local why
	if not okSet then
		why = "the assignment raised: " .. tostring(err)
	else
		local okRead, back = pcall(function() return t.getIndustryProductivityInfo end)
		if not okRead then why = "reading it back raised: " .. tostring(back)
		elseif back ~= ours then why = "the assignment did not stick" end
	end
	if why then
		active = false
		-- ours may be there all the same
		local back, whyBack = putBack(t, orig)
		if not back then why = why .. "; the put-back failed: " .. whyBack end
		st.ours = ours
		fail(why)
		return nil
	end
	st.ours = ours
	return function()
		active = false
		local back, whyBack = putBack(t, orig)
		if not back then fail("the put-back failed: " .. whyBack) end
	end
end

-- The vanilla update fn with the swap in place for targets ({ [industry]
-- = true }), handed swapped (the state with the swapped factors); where
-- the swap cannot be made, handed plain (the factors with the ratio)
-- instead. Both states are made before (nothing between the swap and the
-- pcall raises). The update's error goes on after the put-back.
function M.call(fn, userParams, swapped, plain, dt, targets)
	if st.broken then return fn(userParams, plain, dt) end
	local out = swapIn(targets)
	if not out then return fn(userParams, plain, dt) end
	local ok, res = pcall(fn, userParams, swapped, dt)
	out()
	if not ok then error(res, 0) end
	st.swaps = (st.swaps or 0) + 1
	st.lastAt = os.time()
	return res
end

-- Read only, for the probe (any Lua state, the game unchanged): the
-- guard's record in the save (off: the swap is not used any more, why,
-- offMonth; formula: the forecast it was written with, guardFormula now;
-- staleRecord: one of another formula is there and counts as none until
-- the game script drops it; streak: months off in a row; month and last: the last look,
-- last.industries the values it compared: p, q (EMISSION_EMITTER summed),
-- effP, effQ (swapped), notP, notQ (not swapped), verdict), how many
-- industries the swap is for now (targets), and this Lua state's swaps
-- (state; the update's workers are other Lua states, so a probe's state
-- shows 0 there).
function M.inspect()
	local guard = require "hummer_age_of_mobility::/features/emission_factors/guard.lua"
	local root, why = factors.readScriptState(factors.AOM_GS)
	local g, stale = factors.swapGuard(root)
	g = g or {}
	local _, targets = factors.combine(root, nil, nil, true)
	local n = 0
	for _ in pairs(targets or {}) do n = n + 1 end
	return {
		off = g.off == true, why = g.why, offMonth = g.offMonth, streak = g.streak or 0,
		month = g.month, last = g.last, targets = n, tolerance = guard.TOL, strikes = guard.STRIKES,
		formula = g.formula, staleRecord = stale or nil, guardFormula = guard.FORMULA,
		state = M.status(), unreadable = root == nil and why or nil,
	}
end

return M
