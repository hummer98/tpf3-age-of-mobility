-- price_index: the bank's loan offers follow the price index
-- (D-20261216-03). Vanilla's offer x k = 0.4 x P / c to the million, made
-- by wrappers on loan_util's create functions that act only while loan.gs
-- runs through the mod's script (loadGameScript modifier, price_index on).
local T = ...

local f = T.feature("price_index")
local P = require "hummer_age_of_mobility::/core/price_index.lua"
local loans = require "hummer_age_of_mobility::/features/price_index/loans.lua"

local LOAN_E = 700
local MONTH = 100

-- the inflation setting's level (1..5) as the game hands it, nil: unset
local function params(w, level, extra)
	api.engine.config.getModParams = function()
		if w.paramsFail then error("not ready") end
		local all = { hummer_age_of_mobility = w.modParams, [""] = level and { [P.SETTING_KEY] = level } or {} }
		for k, v in pairs(extra or {}) do all[k] = v end
		return all
	end
	P._resetForTests()
	loans.reset()
end

-- A fake loan_util shaped like vanilla's (loan_util.tl, build 40462): each
-- create function makes a full offer from the year factor c, with the
-- random draws fixed to the range's low end; createAvailableLoans calls
-- them through the table, as vanilla does.
local RANGES = { Small = { 5, 10, 1, 3 }, Medium = { 15, 25, 3, 5 }, Large = { 30, 50, 5, 8 }, ExtraLarge = { 40, 60, 10, 10 } }
local function fakeUtil(w)
	local u = { maximalObtainableLoans = 4 }
	local function make(kind)
		return function()
			local c = loans.vanillaCoef(api.engine.util.getYear())
			local r = RANGES[kind]
			local lo = math.floor(r[1] * c + 0.5)
			w.made = (w.made or 0) + 1
			return { type = kind, amount = lo * 1000000, duration = r[3] * 1200, percentage = r[4] * 0.01, birthDay = w.gameTime }
		end
	end
	u.createSmallLoan, u.createMediumLoan = make("Small"), make("Medium")
	u.createLargeLoan, u.createExtraLargeLoan = make("Large"), make("ExtraLarge")
	function u.createAvailableLoans()
		return { u.createSmallLoan(), u.createMediumLoan(), u.createLargeLoan(), u.createExtraLargeLoan() }
	end
	return u
end

-- the vanilla loan script over that util: handleEvent initNewGame fills
-- the state, update remakes an offer whose birthDay is half a year old
local function fakeScript(u, calls)
	return {
		update = function(_p, state, dt)
			calls[#calls + 1] = "update"
			if dt == 0 then return end
			local t = state:get()
			for i, l in ipairs(t.availableLoans) do
				if l.birthDay + 600 <= api.engine.getComponent(0, "GAME_TIME").gameTime then
					t.availableLoans[i] = u["create" .. l.type .. "Loan"]()
				end
			end
			state:set(t)
		end,
		handleEvent = function(_p, state, _src, id, name)
			calls[#calls + 1] = "handleEvent"
			if id == "" and name == "initNewGame" then
				state:set({ availableLoans = u.createAvailableLoans(), obtainedLoans = {}, freeId = 0 })
			end
		end,
	}
end

-- a world with the loan game script: ug_require answers the fake util and
-- script (w.modules), getEntityForGameScript the loan state
local function world(year, level, extra)
	local w = T.mock.world()
	w.year = year or 1900
	params(w, level, extra)
	loans.useFnImpl, loans.requireImpl = nil, nil
	w.calls = {}
	w.util = fakeUtil(w)
	w.script = fakeScript(w.util, w.calls)
	w.modules["/game_mechanics/finance/loan_util.tl"] = w.util
	w.modules["/game_mechanics/finance/loan.script.tl"] = w.script
	w.modules["/scripts/util.tl"] = { useFn = function(ref)
		local kind = loans.VANILLA_FN.update == ref and "update" or loans.VANILLA_FN.handleEvent == ref and "handleEvent"
		if not kind then error("unknown ref " .. tostring(ref)) end
		return w.script[kind]
	end }
	api.util.getDefaultMonthDuration = function() return MONTH end
	-- the company's income since a time (calcIncomeSince): w.income, a
	-- number or a function of the time asked; 0 (a new game) by default.
	-- w.incomeCalls keeps the times and players asked.
	w.income, w.incomeCalls = 0, {}
	api.engine.util.finance = { calcIncomeSince = function(t, player)
		w.incomeCalls[#w.incomeCalls + 1] = { t = t, player = player }
		if type(w.income) == "function" then return w.income(t) end
		return w.income
	end }
	w.loanState = T.mock.engineState()
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		if name == loans.GS_NAME then return LOAN_E end
		return nil
	end }
	w.add(LOAN_E, "GAME_SCRIPT", setmetatable({}, { __index = function(_, k)
		if k == "state" then return w.loanState.data end
	end }))
	return w
end

local VANILLA_GS = function()
	return {
		updateScript = { fileName = "loan.script@update" },
		handleEventScript = { fileName = "loan.script@handleEvent" },
	}
end

local function k(year, level)
	return loans.factor(year, P.priceAt(year, P.rates(level)))
end

------------------------------------------------------------------------
-- U1 the factor
------------------------------------------------------------------------

T.test("U1 vanilla's year factor: 0.4 in 1900, 2.4 in 2020, held at the ends, 2^mapClamp's steps", function()
	T.near(loans.vanillaCoef(1900), 0.4, 1e-12)
	T.near(loans.vanillaCoef(2020), 2.4, 1e-12)
	T.near(loans.vanillaCoef(1960), 0.4 * math.sqrt(6), 1e-12)
	T.near(loans.vanillaCoef(1850), 0.4, 1e-12, "before 1900")
	T.near(loans.vanillaCoef(2100), 2.4, 1e-12, "after 2020")
	-- loan_util.tl adjustMultiplier, written out with mathutil's mapClamp
	for _, y in ipairs({ 1899, 1900, 1937, 1995, 2019, 2020, 2046 }) do
		local a, b = math.log(0.4) / math.log(2), math.log(2.4) / math.log(2)
		local x = a + (y - 1900) / 120 * (b - a)
		x = math.max(a, math.min(b, x))
		T.near(loans.vanillaCoef(y), 2 ^ x, 1e-12, tostring(y))
	end
	T.eq(loans.vanillaCoef(nil), nil)
	T.eq(loans.factor(nil, 1), nil)
	T.eq(loans.factor(1950, 0), nil)
end)

T.test("U1 k: 1900 P=1 -> 1; normal within 1% of 1 every year 1900..2020; high 1995 ~1.32; normal 2046 ~1.47", function()
	T.near(loans.factor(1900, 1), 1, 1e-12)
	local worst = 0
	for y = 1900, 2020 do
		local d = math.abs(k(y, 3) - 1)
		if d > worst then worst = d end
	end
	T.truthy(worst <= 0.01, "normal 1900..2020 off by " .. worst)
	T.near(k(2020, 3), 0.9949, 0.0005)
	T.near(k(1995, 4), 1.32, 0.01)
	T.near(k(2046, 3), 1.47, 0.01)
	-- the ends: before 1900 the index and c are both at 1900's values; after
	-- 2020 c stays 2.4 while P goes on
	T.near(k(1850, 4), 1, 1e-12)
	T.near(k(2100, 3), 0.4 * 1.015 ^ 200 / 2.4, 1e-9)
	-- the table of the report (research doc, question 3)
	T.near(k(1950, 4), 1.16, 0.01)
	T.near(k(1995, 1), 0.4 / loans.vanillaCoef(1995), 1e-12)
	T.near(k(2020, 5), 2.02, 0.01)
end)

------------------------------------------------------------------------
-- U2 the amount
------------------------------------------------------------------------

T.test("U2 amount: x k to the million, at least a million, a whole number; other fields kept", function()
	T.eq(loans.scaled(4000000, 1), 4000000)
	T.eq(loans.scaled(9000000, 1.16), 10000000)
	T.eq(loans.scaled(9000000, 1.2), 11000000)
	T.eq(loans.scaled(2000000, 0.17), 1000000, "never below a million")
	T.eq(loans.scaled(1000000, 0.01), 1000000)
	local v = loans.scaled(37000000, 1.3333)
	T.eq(v, math.floor(v)); T.eq(v % 1000000, 0)
	local loan = { type = "Medium", amount = 21000000, duration = 3600, percentage = 0.06, birthDay = 77 }
	loans.adjust(loan, 1.32)
	T.eq(loan.amount, 28000000)
	T.eq(loan.aomVanillaAmount, 21000000)
	T.near(loan.aomLoanFactor, 1.32, 1e-12)
	T.eq(loan.type, "Medium"); T.eq(loan.duration, 3600); T.eq(loan.percentage, 0.06); T.eq(loan.birthDay, 77)
	-- k = 1: the amount as it was, still marked
	local same = loans.adjust({ amount = 6000000 }, 1)
	T.eq(same.amount, 6000000); T.eq(same.aomLoanFactor, 1)
	-- left alone: no table, no amount, a cooldown slot, USD's, ours already
	T.eq(loans.adjust(nil, 2), nil)
	local slot = loans.adjust({ type = "Small", cooldownUntil = 5 }, 2)
	T.eq(slot.amount, nil); T.eq(slot.aomLoanFactor, nil)
	T.eq(loans.adjust({ amount = 5e6, usdInflation = 1 }, 2).amount, 5e6)
	T.eq(loans.adjust(loans.adjust({ amount = 5e6 }, 2), 2).amount, 10e6, "scaled once")
end)

------------------------------------------------------------------------
-- U3 the wrappers
------------------------------------------------------------------------

T.test("U3 wrap: the four create functions, once; outside loan.gs's run the amounts are vanilla's", function()
	local w = world(1995, 4)
	local before = {}
	for _, n in ipairs(loans.CREATORS) do before[n] = w.util[n] end
	local mark, what = loans.wrapUtil(w.util)
	T.eq(what, "wrapped")
	for _, n in ipairs(loans.CREATORS) do
		T.truthy(w.util[n] ~= before[n], n .. " wrapped")
		T.eq(mark.originals[n], before[n])
	end
	local wrapped = w.util.createSmallLoan
	local mark2, what2 = loans.wrapUtil(w.util)
	T.eq(what2, "again"); T.eq(mark2, mark)
	T.eq(w.util.createSmallLoan, wrapped, "not wrapped twice")
	-- not inside: as vanilla (the GUI's copy, another caller)
	local l = w.util.createSmallLoan()
	T.eq(l.aomLoanFactor, nil)
	T.eq(l.amount, math.floor(5 * loans.vanillaCoef(1995) + 0.5) * 1e6)
	-- inside: scaled
	local m = loans.inside(mark, w.util.createSmallLoan)
	T.near(m.aomLoanFactor, k(1995, 4), 1e-12)
	T.eq(m.aomVanillaAmount, l.amount)
	T.eq(m.amount, loans.scaled(l.amount, k(1995, 4)))
	T.eq(mark.inside, 0)
end)

T.test("U3 wrap: an original that returns nil or raises; a missing function leaves all four alone", function()
	local w = world(1950, 3)
	w.util.createSmallLoan = function() return nil end
	w.util.createMediumLoan = function() error("boom") end
	local mark = loans.wrapUtil(w.util)
	T.eq(loans.inside(mark, w.util.createSmallLoan), nil)
	local err = T.raises(function() loans.inside(mark, w.util.createMediumLoan) end)
	T.truthy(err:find("boom", 1, true), err)
	T.eq(mark.inside, 0, "the count comes down after an error")
	-- the next offer is scaled again
	T.truthy(loans.inside(mark, w.util.createLargeLoan).aomLoanFactor)
	-- a util without one of them: nothing wrapped
	local u = fakeUtil(w)
	u.createExtraLargeLoan = nil
	local small = u.createSmallLoan
	local m, why = loans.wrapUtil(u)
	T.eq(m, nil); T.truthy(why:find("createExtraLargeLoan", 1, true), why)
	T.eq(u.createSmallLoan, small); T.eq(u[loans.MARK], nil)
	T.eq(loans.wrapUtil(nil), nil)
end)

T.test("U3 script: initNewGame's four offers and a remade one are scaled; vanilla's returns pass on", function()
	local w = world(1950, 4)
	local state = w.loanState
	loans.handleEvent(nil, state, "", "", "initNewGame", nil)
	T.eq(w.calls[1], "handleEvent")
	local kk = k(1950, 4)
	T.near(kk, 1.16, 0.01)
	for i, l in ipairs(state.data.availableLoans) do
		T.near(l.aomLoanFactor, kk, 1e-12, "offer " .. i)
		T.eq(l.amount, loans.scaled(l.aomVanillaAmount, kk))
	end
	T.truthy(w.util[loans.MARK], "loan_util marked")
	T.eq(w.util[loans.MARK].inside, 0)
	-- half a year on, in 1951: remade through the wrapper, the new year's k
	w.year, w.gameTime = 1951, 700
	loans.update(nil, state, 1)
	local l = state.data.availableLoans[1]
	T.near(l.aomLoanFactor, k(1951, 4), 1e-12)
	T.eq(l.birthDay, 700)
	-- dt 0 passes through; another event name changes nothing
	T.eq(loans.update(nil, state, 0), nil)
	loans.handleEvent(nil, state, "", "Loan", "Repay", {})
	-- the thin script resolved by the engine's way calls the same
	local made = w.made
	local fn = T.mock.useFn(loans.OWN.handleEvent)
	local s2 = T.mock.engineState()
	fn(nil, s2, "", "", "initNewGame", nil)
	T.eq(w.made, made + 4)
	T.truthy(s2.data.availableLoans[4].aomLoanFactor)
	T.mock.useFn(loans.OWN.update)(nil, s2, 1)
	T.eq(w.calls[#w.calls], "update")
end)

T.test("U3 script: the vanilla script unresolvable -> nothing called, one warning, retried after RETRY_S", function()
	local w = world(1950, 4)
	w.modules["/scripts/util.tl"] = nil
	w.modules["/game_mechanics/finance/loan.script.tl"] = {}
	w.loanState.data = { availableLoans = {}, obtainedLoans = {}, freeId = 0 }
	local realTime = os.time
	local now = 1000
	os.time = function() return now end
	local ok, err = pcall(function()
		T.eq(loans.update(nil, w.loanState, 1), nil)
		loans.update(nil, w.loanState, 1)
		local asked = #w.required
		loans.update(nil, w.loanState, 1)
		T.eq(#w.required, asked, "not retried every tick")
		w.modules["/game_mechanics/finance/loan.script.tl"] = w.script
		now = now + loans.RETRY_S
		loans.update(nil, w.loanState, 1)
		T.eq(w.calls[#w.calls], "update")
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	T.eq(w.logsWith("cannot load the vanilla loan update"), 1)
	T.eq(#w.calls, 1)
end)

T.test("U3 script: initNewGame missed while handleEvent could not be had -> the update makes the offers first, marked", function()
	local w = world(1950, 4)
	w.modules["/scripts/util.tl"] = nil
	local script = w.script
	w.modules["/game_mechanics/finance/loan.script.tl"] = { update = script.update }
	local realTime = os.time
	local now = 2000
	os.time = function() return now end
	local ok, err = pcall(function()
		-- initNewGame arrives while vanilla's handleEvent cannot be had
		T.eq(loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil), nil)
		T.eq(w.loanState.data, nil)
		-- later it can: the first running update runs initNewGame, then update
		w.modules["/game_mechanics/finance/loan.script.tl"] = script
		now = now + loans.RETRY_S
		loans.update(nil, w.loanState, 1)
	end)
	os.time = realTime
	if not ok then error(err, 0) end
	T.eq(table.concat(w.calls, ","), "handleEvent,update")
	T.eq(#w.loanState.data.availableLoans, 4)
	for i, l in ipairs(w.loanState.data.availableLoans) do
		T.near(l.aomLoanFactor, k(1950, 4), 1e-12, "offer " .. i)
	end
	T.eq(w.util[loans.MARK].inside, 0)
	T.eq(w.logsWith("loan state empty at the update"), 1)
end)

T.test("U3 script: a state already there, or time paused -> no extra initNewGame", function()
	local w = world(1950, 4)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	loans.update(nil, w.loanState, 1)
	loans.update(nil, w.loanState, 1)
	T.eq(table.concat(w.calls, ","), "handleEvent,update,update")
	local w2 = world(1950, 4)
	loans.update(nil, w2.loanState, 0)
	T.eq(table.concat(w2.calls, ","), "update")
	T.eq(w2.loanState.data, nil)
end)

T.test("U3 script: a vanilla error passes on marked as vanilla's, with its traceback; the count comes down", function()
	local w = world(1950, 4)
	w.script.update = function() error("bad state") end
	local err = T.raises(function() loans.update(nil, w.loanState, 0) end)
	T.truthy(err:find(loans.VANILLA_ERROR .. ".*bad state"), err)
	T.truthy(err:find("stack traceback", 1, true), err)
	T.eq(w.util[loans.MARK].inside, 0)
	-- not wrapped here (no loan_util): the same prefix
	local w2 = world(1950, 4)
	w2.modules["/game_mechanics/finance/loan_util.tl"] = nil
	w2.script.handleEvent = function() error("boom") end
	local err2 = T.raises(function() loans.handleEvent(nil, w2.loanState, "", "Loan", "Obtain", {}) end)
	T.truthy(err2:find(loans.VANILLA_ERROR, 1, true), err2)
end)

T.test("U3 patch: both refs -> ours; again; another mod's left alone; check failed -> the refs as they were", function()
	local s, what = loans.patch("::/game_mechanics/finance/loan.gs", VANILLA_GS(), function() return true end)
	T.eq(what, "wrapped")
	T.eq(s.updateScript.fileName, loans.OWN.update)
	T.eq(s.handleEventScript.fileName, loans.OWN.handleEvent)
	T.eq(select(2, loans.patch("::/game_mechanics/finance/loan.gs", s)), "again")
	-- absolute vanilla refs, name forms
	local abs = { updateScript = { fileName = "::/game_mechanics/finance/loan.script@update" },
		handleEventScript = { fileName = "::/game_mechanics/finance/loan.script@handleEvent" } }
	T.eq(select(2, loans.patch("game_mechanics/finance/loan.gs.lua", abs)), "wrapped")
	T.eq(select(2, loans.patch("C:\\x\\game_mechanics\\finance\\loan.gs", VANILLA_GS())), "wrapped")
	T.eq(select(2, loans.patch("::/game_mechanics/finance/xloan.gs", VANILLA_GS())), nil)
	T.eq(select(2, loans.patch("::/game_mechanics/finance/loan.gs.bak", VANILLA_GS())), nil)
	-- another mod's handleEvent: neither is taken
	local other = VANILLA_GS()
	other.handleEventScript.fileName = "usd::/loan@handleEvent"
	local o, w2, ref = loans.patch("::/game_mechanics/finance/loan.gs", other)
	T.eq(w2, "foreign"); T.eq(ref, "usd::/loan@handleEvent")
	T.eq(o.updateScript.fileName, "loan.script@update")
	-- the check fails: nothing changed
	local gs = VANILLA_GS()
	local u, w3, why = loans.patch("::/game_mechanics/finance/loan.gs", gs, function() return false, "no loan_util" end)
	T.eq(w3, "unresolved"); T.eq(why, "no loan_util")
	T.eq(u.updateScript.fileName, "loan.script@update")
	T.eq(u.handleEventScript.fileName, "loan.script@handleEvent")
	T.eq(select(2, loans.patch("::/game_mechanics/finance/loan.gs", nil)), nil)
end)

T.test("U3 loadCheck: true with the modules; false with why when one cannot be had", function()
	local w = world(1950, 3)
	T.eq(loans.loadCheck(), true)
	w.modules["/game_mechanics/finance/loan.script.tl"] = { update = function() end }
	local ok, why = loans.loadCheck()
	T.eq(ok, false); T.truthy(why:find("handleEvent", 1, true), why)
	w.modules["/game_mechanics/finance/loan.script.tl"] = w.script
	w.modules["/game_mechanics/finance/loan_util.tl"] = nil
	ok, why = loans.loadCheck()
	T.eq(ok, false); T.truthy(why:find("loan_util", 1, true), why)
	local real = ug_require
	ug_require = nil
	ok, why = loans.loadCheck()
	ug_require = real
	T.eq(ok, false); T.truthy(why:find("no ug_require", 1, true), why)
end)

------------------------------------------------------------------------
-- U4 off, none, another mod, no ug_require
------------------------------------------------------------------------

T.test("U4 modifier: on -> loan.gs wrapped with one line; off -> no modifier, loan.gs as vanilla's", function()
	local w = world(1900, 3)
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	local s = w.applyModifiers("loadGameScript", "::/game_mechanics/finance/loan.gs", VANILLA_GS())
	T.eq(s.updateScript.fileName, loans.OWN.update)
	T.eq(w.logsWith("price_index: wrapped ::/game_mechanics/finance/loan.gs"), 1)
	local emis = w.applyModifiers("loadGameScript", "::/game_mechanics/emission/emissions.gs", VANILLA_GS())
	T.eq(emis.updateScript.fileName, "loan.script@update", "another game script left alone")
	-- check failed at load: a warning, the refs as they were
	w.modules["/game_mechanics/finance/loan_util.tl"] = nil
	local s2 = w.applyModifiers("loadGameScript", "::/game_mechanics/finance/loan.gs", VANILLA_GS())
	T.eq(s2.updateScript.fileName, "loan.script@update")
	T.eq(w.logsWith("not wrapped ::/game_mechanics/finance/loan.gs"), 1)
	-- off
	local w2 = world(1900, 3)
	T.dispatch.installModifiers({ f }, T.options({ f }, { price_index = 1 }), addModifier)
	T.eq(w2.modifiers.loadGameScript, nil, "no loadGameScript modifier while off")
end)

T.test("U4 none: k = 0.4 / c, the 1900 amount", function()
	local w = world(1995, 1)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	local l = w.loanState.data.availableLoans[1]
	T.near(l.aomLoanFactor, 0.4 / loans.vanillaCoef(1995), 1e-12)
	-- small: 5..10 x 0.4 -> 2 at the low end, as in 1900
	T.eq(l.amount, 2000000)
end)

T.test("U4 Inflation (USD) in the params: offers left alone, one line", function()
	local w = world(1995, 4, { usd_inflation = { usdInflation_priceLevel = 2 } })
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	for _, l in ipairs(w.loanState.data.availableLoans) do T.eq(l.aomLoanFactor, nil) end
	T.eq(w.loanState.data.availableLoans[1].amount, math.floor(5 * loans.vanillaCoef(1995) + 0.5) * 1e6)
	loans.update(nil, w.loanState, 1)
	T.eq(w.logsWith("Inflation (USD)"), 1)
	T.eq(loans.foreignIn({ x = { usdInflation_priceLevel = 1 } }) ~= nil, true)
	T.eq(loans.foreignIn({ hummer_age_of_mobility = {} }), nil)
end)

T.test("U4 no ug_require / loan_util unreadable: vanilla's offers, vanilla still runs, one warning", function()
	local w = world(1995, 4)
	w.modules["/game_mechanics/finance/loan_util.tl"] = nil
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	T.eq(w.calls[1], "handleEvent")
	T.eq(w.loanState.data.availableLoans[1].aomLoanFactor, nil)
	loans.update(nil, w.loanState, 1)
	T.eq(w.logsWith("cannot load " .. loans.UTIL_MODULE), 1)
	-- no ug_require at all: the vanilla script cannot be had either; the
	-- modifier's check keeps loan.gs vanilla's (U3 loadCheck)
	local w2 = world(1995, 4)
	local real = ug_require
	ug_require = nil
	local ok, err = pcall(function()
		T.eq(loans.handleEvent(nil, w2.loanState, "", "", "initNewGame", nil), nil)
	end)
	ug_require = real
	if not ok then error(err, 0) end
	-- a state left from a game with the feature on, now loaded off: the
	-- wrappers stay but loan.gs does not come through ours
	local w3 = world(1995, 4)
	loans.wrapUtil(w3.util)
	w3.script.handleEvent(nil, w3.loanState, "", "", "initNewGame", nil)
	T.eq(w3.loanState.data.availableLoans[1].aomLoanFactor, nil)
end)

T.test("U4 year unreadable: offers left as vanilla makes them", function()
	local w = world(1995, 4)
	w.util.createSmallLoan = function() return { type = "Small", amount = 3e6 } end
	w.year = nil
	local mark = loans.wrapUtil(w.util)
	T.eq(loans.inside(mark, w.util.createSmallLoan).amount, 3e6)
	T.eq(w.logsWith("no year"), 1)
end)

------------------------------------------------------------------------
-- U5 inspect
------------------------------------------------------------------------

T.test("U5 inspect: the same numbers as the wrappers, the offers' fields; nothing sent, nothing wrapped", function()
	local w = world(1995, 4)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	-- the GUI: another Lua state, its loan_util not wrapped
	local guiUtil = fakeUtil(w)
	w.modules["/game_mechanics/finance/loan_util.tl"] = guiUtil
	local small = guiUtil.createSmallLoan
	local sent = #w.sent
	local r = loans.inspect()
	T.eq(#w.sent, sent, "nothing sent")
	T.eq(guiUtil.createSmallLoan, small, "nothing wrapped")
	T.eq(r.wrappedHere, false)
	T.eq(r.year, 1995); T.eq(r.level, 4)
	T.near(r.P, P.priceAt(1995, P.rates(4)), 1e-12)
	T.near(r.c, loans.vanillaCoef(1995), 1e-12)
	T.near(r.k, k(1995, 4), 1e-12)
	T.eq(r.on, true); T.eq(r.foreign, nil)
	T.eq(#r.offers, 4)
	local o = r.offers[2]
	T.eq(o.type, "Medium"); T.eq(o.months, 36); T.near(o.percentage, 0.05, 1e-12)
	T.near(o.aomLoanFactor, r.k, 1e-12)
	T.eq(o.amount, loans.scaled(o.aomVanillaAmount, r.k))
	T.eq(#r.obtained, 0)
	-- in the worker that wrapped: wrappedHere
	w.modules["/game_mechanics/finance/loan_util.tl"] = w.util
	T.eq(loans.inspect().wrappedHere, true)
	-- off in the params; no state
	w.modParams = { price_index = 1 }
	w.loanState.data = nil
	local r2 = loans.inspect()
	T.eq(r2.on, false)
	T.truthy(r2.state and r2.state:find("no state", 1, true), tostring(r2.state))
	-- params unreadable: said so, the rest still there
	w.paramsFail = true
	local r3 = loans.inspect()
	T.eq(r3.params, "unreadable"); T.eq(r3.on, nil); T.eq(r3.year, 1995)
end)

------------------------------------------------------------------------
-- U7 the company's income (D-20261216-21): the four offers raised to
-- INCOME_SHARE of the last 12 months' income, never below the index's
------------------------------------------------------------------------

-- P of a world's year and level, as the wrappers take it
local function Pof(year, level) return P.priceAt(year, P.rates(level)) end

T.test("U7 B1 m: 34.8e8 at P 6.509 -> T 17.4e8, S ~3.06e8, m ~5.69; none, bad or small income -> 1", function()
	T.eq(loans.INCOME_SHARE, 0.5)
	local m, T_, S = loans.incomeFactor(34.8e8, 6.509)
	T.near(T_, 17.4e8, 1)
	T.near(S, 47e6 * 6.509, 1)
	T.near(S, 3.06e8, 0.01e8)
	T.near(m, 17.4e8 / (47e6 * 6.509), 1e-12)
	T.near(m, 5.69, 0.01)
	for _, bad in ipairs({ 0, -5e8, 0 / 0, math.huge, -math.huge, "x", true }) do
		T.eq((loans.incomeFactor(bad, 6.509)), 1, tostring(bad))
	end
	T.eq((loans.incomeFactor(nil, 6.509)), 1, "nil")
	-- T below S: the index's amounts stand
	T.eq((loans.incomeFactor(9e7, 1)), 1, "T 4.5e7 < S 4.7e7")
	T.near((loans.incomeFactor(1e8, 1)), 5e7 / 47e6, 1e-12, "T just above S")
	-- no price index: nothing raised
	T.eq((loans.incomeFactor(34.8e8, nil)), 1)
	T.eq((loans.incomeFactor(34.8e8, 0)), 1)
end)

T.test("U7 texts: the share in percent from INCOME_SHARE; the description says it", function()
	T.eq(loans.incomeSharePercent(), 50)
	local saved = loans.INCOME_SHARE
	loans.INCOME_SHARE = 0.4
	local p40 = loans.incomeSharePercent()
	loans.INCOME_SHARE = 0.355
	local p36 = loans.incomeSharePercent()
	loans.INCOME_SHARE = saved
	T.eq(p40, 40); T.eq(p36, 36, "rounded")
	-- the feature's description (built at load from the same constant)
	T.truthy(f.description.ja:find("直近12か月の運賃・貨物の収入のおよそ50%になるまで引き上げます。", 1, true), f.description.ja)
	T.truthy(f.description.en:find("would add up to about 50% of the last 12 months' fare and freight income. ", 1, true), f.description.en)
end)

T.test("U7 B1 S: the middles of vanilla's four ranges (the fake util's literals) x 0.4 x P", function()
	local sum = 0
	for _, kind in ipairs({ "Small", "Medium", "Large", "ExtraLarge" }) do
		local r, mine = RANGES[kind], loans.RANGES[kind]
		T.truthy(mine, kind)
		T.eq(mine[1], r[1], kind .. " low"); T.eq(mine[2], r[2], kind .. " high")
		sum = sum + (r[1] + r[2]) / 2
	end
	T.eq(sum, 117.5)
	T.near(loans.incomeBase(1), 47e6, 1e-6)
	T.near(loans.incomeBase(6.509), 47e6 * 6.509, 1e-6)
	T.eq(loans.incomeBase(nil), nil)
end)

T.test("U7 B2 amount: vanilla 94e6 x k 1.357 x m to the million; m = 1 is the index's amount to the yen", function()
	local m = loans.incomeFactor(34.8e8, 6.509)
	local l = loans.adjust({ type = "ExtraLarge", amount = 94e6 }, 1.357, m)
	T.eq(l.amount, math.floor(94 * 1.357 * m + 0.5) * 1e6)
	T.eq(l.aomVanillaAmount, 94e6); T.near(l.aomLoanFactor, 1.357, 1e-12); T.near(l.aomIncomeFactor, m, 1e-12)
	-- m = 1: the same as without it
	for _, a in ipairs({ 1e6, 2e6, 9e6, 37e6, 94e6, 144e6 }) do
		for _, kk in ipairs({ 0.17, 0.474, 1, 1.16, 1.357, 3.464 }) do
			T.eq(loans.adjust({ amount = a }, kk, 1).amount, loans.adjust({ amount = a }, kk).amount, a .. " x " .. kk)
		end
	end
	-- no m given: no income field (an older caller)
	T.eq(loans.adjust({ amount = 9e6 }, 1.2).aomIncomeFactor, nil)
end)

-- a world in 2005 at "normal" with this income over the last year
local function richWorld(income, gameTime)
	local w = world(2005, 3)
	w.income = income
	w.gameTime = gameTime or 5000
	return w
end

T.test("U7 B3 script: the same m on all four offers, kept on each; marked offers not raised again", function()
	local w = richWorld(34.8e8)
	local kk, Pn = k(2005, 3), Pof(2005, 3)
	local m = loans.incomeFactor(34.8e8, Pn)
	T.truthy(m > 1, "m " .. m)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	local sum = 0
	for i, l in ipairs(w.loanState.data.availableLoans) do
		T.near(l.aomIncomeFactor, m, 1e-12, "offer " .. i)
		T.near(l.aomLoanFactor, kk, 1e-12, "offer " .. i)
		T.eq(l.amount, loans.scaled(l.aomVanillaAmount, kk * m), "offer " .. i)
		sum = sum + l.amount
	end
	-- the fake draws the low ends, so the four come to below T; a rough check
	T.truthy(sum > 0.5 * 17.4e8 and sum < 17.4e8, "sum " .. sum)
	-- an offer already marked stays as it is
	local first = w.loanState.data.availableLoans[1]
	local before = first.amount
	loans.adjust(first, kk, m)
	T.eq(first.amount, before)
	-- the income asked: a year back from now, the player's
	local call = w.incomeCalls[#w.incomeCalls]
	T.eq(call.t, 5000 - 1200); T.eq(call.player, 99)
end)

T.test("U7 B3 a huge income (1e12): amounts stay whole multiples of a million", function()
	local w = richWorld(1e12)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	for i, l in ipairs(w.loanState.data.availableLoans) do
		T.truthy(l.aomIncomeFactor > 1000, "m " .. tostring(l.aomIncomeFactor))
		T.eq(l.amount, math.floor(l.amount), "offer " .. i .. " whole")
		T.eq(l.amount % 1000000, 0, "offer " .. i .. " to the million")
		T.truthy(l.amount < math.huge and l.amount == l.amount, "finite")
	end
end)

T.test("U7 B4 income read: a year back, never before 0; months read; a remade offer takes the new income", function()
	local w = richWorld(34.8e8, 700)
	local inc, months = loans.readIncome12()
	T.eq(inc, 34.8e8); T.eq(months, 7)
	T.eq(w.incomeCalls[1].t, 0, "not negative")
	w.gameTime = 5000
	inc, months = loans.readIncome12()
	T.eq(months, 12); T.eq(w.incomeCalls[2].t, 3800)
	-- the income asked is "since" that time: a function of it
	w.income = function(t) return t == 3800 and 1e10 or 0 end
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	T.near(w.loanState.data.availableLoans[1].aomIncomeFactor, loans.incomeFactor(1e10, Pof(2005, 3)), 1e-12)
	-- half a year on, the income gone: the remade offer is back at m = 1
	w.income = 0
	w.gameTime = 5000 + 700
	loans.update(nil, w.loanState, 1)
	local l = w.loanState.data.availableLoans[1]
	T.eq(l.birthDay, 5700); T.eq(l.aomIncomeFactor, 1)
	T.eq(l.amount, loans.scaled(l.aomVanillaAmount, k(2005, 3)))
end)

T.test("U7 B4 income unreadable -> m = 1, the index's amounts, one warning per Lua state", function()
	local cases = {
		{ "no finance", function(w) api.engine.util.finance = nil end, "calcIncomeSince" },
		{ "no function", function(w) api.engine.util.finance = {} end, "calcIncomeSince" },
		{ "raises", function(w) w.income = function() error("not now") end end, "not now" },
		{ "not a number", function(w) w.income = "lots" end, "string" },
		{ "NaN", function(w) w.income = 0 / 0 end, "nan" },
		{ "no player", function(w) api.engine.util.getPlayer = nil end, "getPlayer" },
		{ "no year length", function(w) api.util.getDefaultYearDuration = function() error("x") end end, "year" },
	}
	for _, c in ipairs(cases) do
		local w = richWorld(34.8e8)
		c[2](w)
		loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
		for i, l in ipairs(w.loanState.data.availableLoans) do
			T.eq(l.aomIncomeFactor, 1, c[1] .. " offer " .. i)
			T.eq(l.amount, loans.scaled(l.aomVanillaAmount, k(2005, 3)), c[1] .. " offer " .. i)
		end
		w.gameTime = 5700
		loans.update(nil, w.loanState, 1)
		T.eq(w.logsWith("price_index: WARNING company income unreadable"), 1, c[1])
		local inc, why = loans.readIncome12()
		T.eq(inc, nil, c[1])
		T.truthy(type(why) == "string" and why:lower():find(c[3]:lower(), 1, true), c[1] .. ": " .. tostring(why))
		-- a new Lua state says it again
		loans.reset()
		w.gameTime = 6400
		loans.update(nil, w.loanState, 1)
		T.eq(w.logsWith("price_index: WARNING company income unreadable"), 2, c[1] .. " next state")
	end
end)

-- the engine's calls are callable values whose type() may be "table"
-- (measured in build 40464 for calcIncomeSince, game script and GUI;
-- core/res.lua): a callable table wrapping fn
local function callable(fn)
	return setmetatable({}, { __call = function(_, ...) return fn(...) end })
end

T.test("U7 B4 engine calls as callable tables: the income is read, m > 1", function()
	local cases = {
		{ "calcIncomeSince", function(w)
			local f = api.engine.util.finance.calcIncomeSince
			api.engine.util.finance.calcIncomeSince = callable(f)
		end },
		{ "getPlayer", function(w) api.engine.util.getPlayer = callable(api.engine.util.getPlayer) end },
		{ "getDefaultYearDuration", function(w) api.util.getDefaultYearDuration = callable(api.util.getDefaultYearDuration) end },
		{ "all three", function(w)
			api.engine.util.finance.calcIncomeSince = callable(api.engine.util.finance.calcIncomeSince)
			api.engine.util.getPlayer = callable(api.engine.util.getPlayer)
			api.util.getDefaultYearDuration = callable(api.util.getDefaultYearDuration)
		end },
	}
	for _, c in ipairs(cases) do
		local w = richWorld(34.8e8)
		c[2](w)
		local inc, months = loans.readIncome12()
		T.eq(inc, 34.8e8, c[1] .. ": " .. tostring(months)); T.eq(months, 12, c[1])
		T.eq(w.incomeCalls[#w.incomeCalls].player, 99, c[1])
		local m = loans.incomeFactor(34.8e8, Pof(2005, 3))
		T.truthy(m > 1, c[1] .. " m " .. m)
		loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
		for i, l in ipairs(w.loanState.data.availableLoans) do
			T.near(l.aomIncomeFactor, m, 1e-12, c[1] .. " offer " .. i)
		end
		local r = loans.inspect()
		T.eq(r.incomeWhy, nil, c[1]); T.near(r.m, m, 1e-12, c[1])
		T.eq(w.logsWith("company income unreadable"), 0, c[1])
	end
end)

T.test("U7 B4 engine calls that are not callable (a number, a string) -> m = 1 and why", function()
	local cases = {
		{ "calcIncomeSince 5", function(w) api.engine.util.finance.calcIncomeSince = 5 end, "calcIncomeSince" },
		{ "calcIncomeSince string", function(w) api.engine.util.finance.calcIncomeSince = "x" end, "calcIncomeSince" },
		{ "getPlayer 7", function(w) api.engine.util.getPlayer = 7 end, "getPlayer" },
		{ "getDefaultYearDuration string", function(w) api.util.getDefaultYearDuration = "x" end, "year" },
	}
	for _, c in ipairs(cases) do
		local w = richWorld(34.8e8)
		c[2](w)
		local inc, why = loans.readIncome12()
		T.eq(inc, nil, c[1])
		T.truthy(type(why) == "string" and why:lower():find(c[3]:lower(), 1, true), c[1] .. ": " .. tostring(why))
		loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
		for i, l in ipairs(w.loanState.data.availableLoans) do
			T.eq(l.aomIncomeFactor, 1, c[1] .. " offer " .. i)
		end
		local r = loans.inspect()
		T.eq(r.m, 1, c[1]); T.truthy(type(r.incomeWhy) == "string", c[1])
	end
end)

T.test("U7 B4 no income yet (0 or below) -> m = 1, one plain line per state, no warning", function()
	for _, inc in ipairs({ 0, -3e7 }) do
		local w = richWorld(inc)
		loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
		w.gameTime = 5700
		loans.update(nil, w.loanState, 1)
		for _, l in ipairs(w.loanState.data.availableLoans) do T.eq(l.aomIncomeFactor, 1) end
		T.eq(w.logsWith("no company income over the last 12 months"), 1, tostring(inc))
		T.eq(w.logsWith("WARNING"), 0, tostring(inc))
	end
end)

T.test("U7 B5 off, Inflation (USD), another mod's script: the income is not even asked", function()
	-- off: loan.gs does not come through ours, the wrappers stay idle
	local w = richWorld(34.8e8)
	loans.wrapUtil(w.util)
	w.script.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	T.eq(#w.incomeCalls, 0, "off")
	for _, l in ipairs(w.loanState.data.availableLoans) do T.eq(l.aomIncomeFactor, nil); T.eq(l.aomLoanFactor, nil) end
	-- Inflation (USD)
	local w2 = world(2005, 3, { usd_inflation = { usdInflation_priceLevel = 2 } })
	w2.income, w2.gameTime = 34.8e8, 5000
	loans.handleEvent(nil, w2.loanState, "", "", "initNewGame", nil)
	T.eq(#w2.incomeCalls, 0, "Inflation (USD)")
	for _, l in ipairs(w2.loanState.data.availableLoans) do T.eq(l.aomIncomeFactor, nil) end
	-- another mod's loan script: the patch leaves loan.gs alone (U3 patch)
	local other = VANILLA_GS()
	other.updateScript.fileName = "usd::/loan@update"
	T.eq(select(2, loans.patch("::/game_mechanics/finance/loan.gs", other)), "foreign")
	-- year unreadable: no k, no income asked
	local w3 = richWorld(34.8e8)
	w3.util.createSmallLoan = function() return { type = "Small", amount = 3e6 } end
	w3.year = nil
	local mark = loans.wrapUtil(w3.util)
	T.eq(loans.inside(mark, w3.util.createSmallLoan).amount, 3e6)
	T.eq(#w3.incomeCalls, 0, "no year")
end)

T.test("U7 B6 inspect: income12 (income, months), target, base, m; the offers' aomIncomeFactor", function()
	local w = richWorld(34.8e8)
	loans.handleEvent(nil, w.loanState, "", "", "initNewGame", nil)
	local r = loans.inspect()
	local Pn = Pof(2005, 3)
	local m, T_, S = loans.incomeFactor(34.8e8, Pn)
	T.eq(r.income12.income, 34.8e8); T.eq(r.income12.months, 12)
	T.near(r.target, T_, 1e-6); T.near(r.base, S, 1e-6); T.near(r.m, m, 1e-12)
	T.eq(r.incomeShare, 0.5)
	T.near(r.offers[4].aomIncomeFactor, m, 1e-12)
	-- unreadable: why, m = 1, no target
	api.engine.util.finance = nil
	local r2 = loans.inspect()
	T.eq(r2.income12, nil); T.eq(r2.m, 1); T.eq(r2.target, nil)
	T.truthy(type(r2.incomeWhy) == "string", tostring(r2.incomeWhy))
	T.near(r2.base, S, 1e-6)
	-- inspect logs nothing about the income
	T.eq(w.logsWith("income"), 0)
end)

------------------------------------------------------------------------
-- U6 no base file overwritten
------------------------------------------------------------------------

T.test("U6 no game_mechanics/finance file in the mod; the patch changes only the two refs", function()
	local p = io.popen('cd "' .. T.root .. '" && find content -path "*game_mechanics*" 2>/dev/null')
	local found = p:read("*a")
	p:close()
	T.eq(found, "", "files under a game_mechanics folder")
	local gs = VANILLA_GS()
	gs.updateScript.params = { a = 1 }
	gs.other = { x = 2 }
	gs.handleEventScript.extra = "keep"
	local s = loans.patch("::/game_mechanics/finance/loan.gs", gs, function() return true end)
	T.eq(s.updateScript.params.a, 1); T.eq(s.other.x, 2); T.eq(s.handleEventScript.extra, "keep")
	local keys = {}
	for key in pairs(s) do keys[#keys + 1] = key end
	table.sort(keys)
	T.eq(table.concat(keys, ","), "handleEventScript,other,updateScript")
end)

-- the economy tab's price index row lists the loan amounts too
-- (approved 2026-12-16): the row says where the index applies
T.test("texts: the price index row lists the bank's loan amounts", function()
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local told = tabs.rowsOf("price_index")
	T.eq(told.tab, "economy")
	local r
	for _, row in ipairs(told.rows) do if row.cond.ja == "物価指数" then r = row break end end
	T.truthy(r, "the price index row")
	T.eq(r.res.ja, "インフレ「普通」で年1.5%ずつ上がり、2020年には1900年の約6倍になります。運賃と貨物の収入、建設費、維持費、車両の値段・売却額・運行費・整備費、融資の額に掛かります")
	T.eq(r.res.en, "Rises 1.5% a year at \"Normal\" inflation, to about six times its 1900 level by 2020. It applies to fares and freight income, construction, upkeep, vehicles' purchase and sale prices, running and maintenance costs, and loan amounts")
	-- the first row of the "物価" group
	local eco
	for _, t in ipairs(tabs.TABS) do if t.key == "economy" then eco = t end end
	local g
	for _, grp in ipairs(eco.groups) do if grp.title and grp.title.ja == "物価" then g = grp end end
	T.eq(g.rows[1], r)
end)
