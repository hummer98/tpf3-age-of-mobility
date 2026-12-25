-- The bank's loan offers follow the price index (D-20261216-03, addendum 1):
-- a new offer's amount is vanilla's 1900 amount x P, so changing the
-- inflation setting moves the offers as it moves every other price, and the
-- offers keep rising after 2020 with the index. Rates, durations, the
-- number of loans and the loans already taken are vanilla's.
--
-- Vanilla [source, game_mechanics/finance/loan_util.tl 7-58, build 40462,
-- the same in stable 40444]: an offer is math.random(round(a c),
-- round(b c)) x 1,000,000, c = 2^mapClamp(year, 1900, 2020, log2 0.4,
-- log2 2.4) = 0.4 x 6^((year - 1900) / 120), held at the ends. The year
-- factor c is a local of loan_util, so it is copied here (M.vanillaCoef);
-- an offer made by vanilla is then scaled by k = 0.4 x P / c (M.factor)
-- and rounded to the million (M.scaled), as vanilla's amounts always are.
--
-- Where: the offers live in the loan game script's state (loan.gs) and are
-- made only by loan_util's four create functions, called from that game
-- script (loan.script.tl: initNewGame, and the update remaking an offer
-- half a year old or after its cooldown). The finance window only reads
-- the state, and a loan taken is booked at the state's amount (Obtain uses
-- its second loan, the window's copy of the state), so the GUI's own
-- loan_util is left alone. The loadGameScript modifier (M.patch, installed
-- while price_index is on) points loan.gs's update and handleEvent at
-- loan.script.lua of this feature; there, in whatever Lua state the engine
-- runs it, loan_util is wrapped once (a mark on the module table) and the
-- vanilla function is called with the "inside" count of that mark raised:
-- the wrappers change an amount only then. A Lua state that outlives a
-- load (core/load_marker.lua) may keep the wrappers into a game with the
-- feature off; loan.gs then does not come through here, nothing raises the
-- count, and the offers are vanilla's. No base file is overwritten.
--
-- The company's income (D-20261216-21): when INCOME_SHARE of the income
-- over the last year is more than the four offers come to at the index's
-- amounts, all four are raised by the same m = max(1, T / S), so the ratio
-- between them and vanilla's draws stay; an offer is then vanilla's x k x m
-- to the million. T = INCOME_SHARE x calcIncomeSince(now - one year,
-- player), the income vanilla's achievements script reads the same way
-- (transport income: fares and freight, no subsidies or loans).
-- S = the middles of vanilla's four ranges x 0.4 x P (M.RANGES: the ranges
-- are literals inside the create functions, not readable from outside).
-- m is worked out when an offer is made; an income unreadable, not a
-- number or not above 0 gives m = 1, the index's amounts.
--
-- Left alone: another mod's loan script (M.patch "foreign"), and a game
-- with "Inflation (USD)" (mod.io 6436200, params with usdInflation_priceLevel),
-- which scales the same offers itself. Anything unreadable (ug_require,
-- loan_util, a create function, the vanilla script, the year) leaves the
-- offers as vanilla makes them, with one log line per Lua state.
local logs = require "hummer_age_of_mobility::/core/log.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"

local M = {}

M.ID = "price_index"

-- the base game script, as the modifier's fileName ends (any prefix)
M.GS_PATH = "game_mechanics/finance/loan.gs"
-- the same, as getEntityForGameScript names it (finances_loan_gui.tl)
M.GS_NAME = "::/game_mechanics/finance/loan.gs"
-- its scripts as loan.gs.lua names them (relative), and absolute
M.VANILLA = {
	["loan.script@update"] = "update", ["::/game_mechanics/finance/loan.script@update"] = "update",
	["loan.script@handleEvent"] = "handleEvent", ["::/game_mechanics/finance/loan.script@handleEvent"] = "handleEvent",
}
M.VANILLA_FN = {
	update = "::/game_mechanics/finance/loan.script@update",
	handleEvent = "::/game_mechanics/finance/loan.script@handleEvent",
}
-- the vanilla script loaded directly: the .tl ends in `return loanScript`
M.VANILLA_MODULE = "::/game_mechanics/finance/loan.script.tl"
M.UTIL_MODULE = "::/game_mechanics/finance/loan_util.tl"
-- ours, content/features/price_index/loan.script.lua
M.OWN = {
	update = "hummer_age_of_mobility::/features/price_index/loan.script@update",
	handleEvent = "hummer_age_of_mobility::/features/price_index/loan.script@handleEvent",
}
M.CREATORS = { "createSmallLoan", "createMediumLoan", "createLargeLoan", "createExtraLargeLoan" }
-- on loan_util's table: { inside = n, originals = { name = fn } }
M.MARK = "__aomPriceIndex"
-- Inflation (USD)'s setting key, its mark on loan_util and on an offer
M.USD_PARAM = "usdInflation_priceLevel"
M.USD_MARK = "__usdInflation"
M.USD_FIELD = "usdInflation"
-- the fields AoM adds to an offer it scaled (numbers only: the state is
-- saved, and loan_util.isEqual / createNewObtainedLoan ignore them)
M.FIELD_FACTOR = "aomLoanFactor"
M.FIELD_VANILLA = "aomVanillaAmount"
M.FIELD_INCOME = "aomIncomeFactor"

-- The share of the last year's income the four offers come to at the
-- least (D-20261216-21). A value to tune in test play; the player's texts
-- take it from here.
M.INCOME_SHARE = 0.5

-- INCOME_SHARE in percent, for the texts (the economy tab's row, the
-- feature's description, the mod list's line): they say what is set here
function M.incomeSharePercent()
	return math.floor(M.INCOME_SHARE * 100 + 0.5)
end

-- vanilla's four ranges in millions before the year factor (loan_util.tl
-- 12-58, build 40464, the same in stable 40444): their middles make S
M.RANGES = {
	Small = { 5, 10 }, Medium = { 15, 25 }, Large = { 30, 50 }, ExtraLarge = { 40, 60 },
}

-- vanilla's year factor (loan_util.tl adjustMultiplier)
M.YEAR_FROM, M.YEAR_TO = 1900, 2020
M.COEF_FROM, M.COEF_TO = 0.4, 2.4
M.UNIT = 1000000

-- a worker that could not load the vanilla script tries again this often
-- (seconds): the update runs every tick, util.useFn logs its own error on
-- every failed call
M.RETRY_S = 60

------------------------------------------------------------------------
-- the numbers
------------------------------------------------------------------------

local function log2(x) return math.log(x) / math.log(2) end

-- vanilla's c for a calendar year, the same steps as loan_util (mapClamp
-- of the exponent), nil for no year
function M.vanillaCoef(year)
	year = tonumber(year)
	if not year or year ~= year then return nil end
	local a, b = log2(M.COEF_FROM), log2(M.COEF_TO)
	local e = a + (year - M.YEAR_FROM) / (M.YEAR_TO - M.YEAR_FROM) * (b - a)
	if e < a then e = a elseif e > b then e = b end
	return 2 ^ e
end

-- k for a year and a price index: vanilla's amount x k = its 1900 amount x P
function M.factor(year, P)
	local c = M.vanillaCoef(year)
	P = tonumber(P)
	if not c or not P or P ~= P or P <= 0 or P == math.huge then return nil end
	return M.COEF_FROM * P / c
end

-- an amount x k to the million, at least one million, a whole number
-- (the state's amount is an integer, and the journal entry takes it)
function M.scaled(amount, k)
	local n = math.floor(amount * k / M.UNIT + 0.5)
	if n < 1 then n = 1 end
	local v = n * M.UNIT
	if math.tointeger then v = math.tointeger(v) or v end
	return v
end

-- S: what the four offers come to at the index's amounts, the middle of
-- each range (in money), nil without a usable P
function M.incomeBase(P)
	P = tonumber(P)
	if not P or P ~= P or P <= 0 or P == math.huge then return nil end
	local sum = 0
	for _, r in pairs(M.RANGES) do sum = sum + (r[1] + r[2]) / 2 end
	return sum * M.UNIT * M.COEF_FROM * P
end

-- m for the last year's income and P, with T and S: 1 when the income is
-- not a finite number above 0, P is unusable, or T does not reach S
function M.incomeFactor(income, P)
	local S = M.incomeBase(P)
	if type(income) ~= "number" or income ~= income or income <= 0 or income == math.huge then return 1, nil, S end
	local T = M.INCOME_SHARE * income
	if not S then return 1, T, nil end
	if T <= S then return 1, T, S end
	return T / S, T, S
end

-- An offer scaled by k (and m, the income's factor, 1 when nil) in place,
-- with the fields (the income's only when m is given); an offer that is
-- not a table, has no number for an amount, or was scaled by Inflation
-- (USD) or by AoM already stays as it is. Returns the offer.
function M.adjust(loan, k, m)
	if type(loan) ~= "table" or type(k) ~= "number" then return loan end
	if loan[M.USD_FIELD] ~= nil or loan[M.FIELD_FACTOR] ~= nil then return loan end
	local amount = tonumber(loan.amount)
	if not amount or amount ~= amount or amount <= 0 then return loan end
	loan[M.FIELD_VANILLA] = amount
	loan[M.FIELD_FACTOR] = k
	if type(m) == "number" then loan[M.FIELD_INCOME] = m end
	-- m = 1 multiplies exactly: the amount is the index's to the yen
	loan.amount = M.scaled(amount, type(m) == "number" and k * m or k)
	return loan
end

------------------------------------------------------------------------
-- what the game says now (per Lua state)
------------------------------------------------------------------------

local cache = {}

-- tests and a new state start clean
function M.reset() cache = {} end

local function warnOnce(key, msg)
	cache.warned = cache.warned or {}
	if cache.warned[key] then return end
	cache.warned[key] = true
	logs.say(M.ID .. ": WARNING " .. msg)
end

local function infoOnce(key, msg)
	cache.warned = cache.warned or {}
	if cache.warned[key] then return end
	cache.warned[key] = true
	logs.say(M.ID .. ": " .. msg)
end

local function modParams()
	if not (api and api.engine and api.engine.config and api.engine.config.getModParams) then return nil, "no getModParams" end
	local ok, all = pcall(api.engine.config.getModParams)
	if not ok then return nil, tostring(all) end
	if type(all) ~= "table" then return nil, "params " .. type(all) end
	return all
end

-- The reason AoM leaves the offers alone (another mod scales them), nil
-- when none. allParams: every mod's params by id. Kept once the params
-- could be read (they only change with a load).
function M.foreignIn(allParams)
	if type(allParams) ~= "table" then return nil end
	for id, p in pairs(allParams) do
		if type(p) == "table" and p[M.USD_PARAM] ~= nil then
			return "Inflation (USD) (" .. tostring(id) .. ") scales the loans"
		end
	end
	return nil
end

function M.foreign()
	if cache.foreignRead then return cache.foreign end
	local all = modParams()
	if all == nil then return nil end
	cache.foreignRead, cache.foreign = true, M.foreignIn(all)
	return cache.foreign
end

-- Whether price_index is switched on in the game's params (inspect only:
-- the wrappers act only when loan.gs came through the modifier, which is
-- installed while it is on). nil when the params cannot be read.
function M.isOn()
	local all = modParams()
	if all == nil then return nil end
	local f = require "hummer_age_of_mobility::/features/price_index.lua"
	local o = registry.options({ f }, all[registry.MOD_ID])
	return o[M.ID] and o[M.ID].enabled == true
end

-- The numbers an offer made now gets: year, level (nil: unread, taken as
-- normal by core/price_index.lua), P, c, k; why when k cannot be had.
function M.current()
	local year = priceIndex.year()
	local rates = priceIndex.currentRates()
	local out = { year = year, level = rates.level, levelFactor = rates.factor }
	if not year then out.why = "no year"; return out end
	out.P = priceIndex.priceAt(year, rates)
	out.c = M.vanillaCoef(year)
	out.k = M.factor(year, out.P)
	if not out.k then out.why = "no factor" end
	return out
end

-- The company's income over the last year (calcIncomeSince of now - one
-- year, never before 0) and the months that covers, or nil and why. Each
-- engine call is looked up first and pcall'd: an engine without one
-- (another build) leaves the offers at the index's amounts.
function M.readIncome12()
	-- nil only, not a type check: the engine's calls are callable values
	-- whose type() is "table" (calcIncomeSince measured in build 40464,
	-- game script and GUI; core/res.lua); one that cannot be called fails
	-- in the pcall below and gives why
	local okC, calc = pcall(function() return api.engine.util.finance.calcIncomeSince end)
	if not okC or calc == nil then return nil, "no api.engine.util.finance.calcIncomeSince" end
	local okG, getPlayer = pcall(function() return api.engine.util.getPlayer end)
	if not okG or getPlayer == nil then return nil, "no api.engine.util.getPlayer" end
	local okY, rawY = pcall(function() return api.util.getDefaultYearDuration() end)
	local Y = okY and tonumber(rawY) or nil
	if not Y or Y <= 0 then return nil, "no year length (" .. tostring(rawY) .. ")" end
	-- the game time as loan.script.tl reads it
	local okT, rawNow = pcall(function()
		return api.engine.getComponent(api.engine.util.getWorld(), api.type.ComponentType.GAME_TIME).gameTime
	end)
	local now = okT and tonumber(rawNow) or nil
	if not now then return nil, "no game time (" .. tostring(rawNow) .. ")" end
	local okP, player = pcall(getPlayer)
	if not okP then return nil, "getPlayer: " .. tostring(player) end
	local since = now - Y
	if since < 0 then since = 0 end
	local ok, income = pcall(calc, since, player)
	if not ok then return nil, "calcIncomeSince: " .. tostring(income) end
	if type(income) ~= "number" then return nil, "calcIncomeSince gave " .. type(income) end
	if income ~= income or income == math.huge or income == -math.huge then return nil, "calcIncomeSince gave " .. tostring(income) end
	return income, math.floor((now - since) / (Y / 12) + 0.5)
end

-- The income's numbers for an offer made now at P: { income, months,
-- target, base, m, why }; m is 1 when the income cannot be had.
function M.incomeNow(P)
	local out = {}
	local income, months = M.readIncome12()
	if income == nil then out.why = months else out.income, out.months = income, months end
	out.m, out.target, out.base = M.incomeFactor(income, P)
	return out
end

------------------------------------------------------------------------
-- the wrappers on loan_util
------------------------------------------------------------------------

-- Called by a wrapper with an offer just made by vanilla, mark: the
-- module's mark (inside > 0 while loan.gs runs through here).
local function onOffer(mark, loan)
	if (mark.inside or 0) <= 0 then return loan end
	if M.foreign() then
		infoOnce("foreign", "loan offers left as vanilla makes them: " .. tostring(cache.foreign))
		return loan
	end
	local cur = M.current()
	if not cur.k then
		warnOnce("year", "loan offers left as vanilla makes them: " .. tostring(cur.why))
		return loan
	end
	local okI, inc = pcall(M.incomeNow, cur.P)
	local m = 1
	if not okI then
		warnOnce("income", "company income unreadable (" .. tostring(inc) .. "): loan offers at the price index's amounts")
	elseif inc.why then
		warnOnce("income", "company income unreadable (" .. tostring(inc.why) .. "): loan offers at the price index's amounts")
	else
		-- a new game has none yet: a plain line, not a warning
		if inc.income <= 0 then
			infoOnce("income0", "no company income over the last 12 months yet: loan offers at the price index's amounts")
		end
		m = inc.m
	end
	local ok, err = pcall(M.adjust, loan, cur.k, m)
	if not ok then warnOnce("adjust", "a loan offer could not be scaled: " .. tostring(err)) end
	return loan
end

-- Wraps util's four create functions once (the mark on the table).
-- Returns the mark and "wrapped" / "again", or nil and why (nothing is
-- changed then: a missing function leaves all four as they are).
function M.wrapUtil(util)
	if type(util) ~= "table" then return nil, "loan_util is " .. type(util) end
	local mark = util[M.MARK]
	if type(mark) == "table" then return mark, "again" end
	for _, name in ipairs(M.CREATORS) do
		if type(util[name]) ~= "function" then return nil, "loan_util." .. name .. " is " .. type(util[name]) end
	end
	mark = { inside = 0, originals = {} }
	for _, name in ipairs(M.CREATORS) do
		local orig = util[name]
		mark.originals[name] = orig
		util[name] = function(...)
			-- an error of the original passes on as vanilla's would
			return onOffer(mark, orig(...))
		end
	end
	util[M.MARK] = mark
	return mark, "wrapped"
end

-- requireImpl / useFnImpl: tests inject them
M.requireImpl = nil
M.useFnImpl = nil

local function req(path)
	local r = M.requireImpl
	if not r then
		if type(ug_require) ~= "function" then error("no ug_require") end
		r = ug_require
	end
	return r(path)
end

-- This Lua state's loan_util, wrapped (its mark), nil when it cannot be
-- had: one try per state, as a failed ug_require leaves an entry on the
-- base's require stack (TF3 knowledge, script.md).
local function ensureWrapped()
	if cache.mark then return cache.mark end
	if cache.utilFailed then return nil end
	local ok, util = pcall(req, M.UTIL_MODULE)
	if not ok then
		cache.utilFailed = true
		warnOnce("util", "cannot load " .. M.UTIL_MODULE .. " (" .. tostring(util) .. "): loan offers left as vanilla makes them in this Lua state")
		return nil
	end
	local mark, what = M.wrapUtil(util)
	if not mark then
		cache.utilFailed = true
		warnOnce("util", "loan_util not wrapped (" .. tostring(what) .. "): loan offers left as vanilla makes them in this Lua state")
		return nil
	end
	cache.mark = mark
	return mark
end
M.ensureWrapped = ensureWrapped

-- The vanilla update / handleEvent, resolved once per state; a failure is
-- kept for RETRY_S seconds.
local function resolve(kind)
	cache.fns = cache.fns or {}
	if cache.fns[kind] then return cache.fns[kind] end
	cache.failedAt = cache.failedAt or {}
	local now = os.time()
	if cache.failedAt[kind] and now - cache.failedAt[kind] < M.RETRY_S then return nil end
	local errs = {}
	local ok, res = pcall(function()
		local useFn = M.useFnImpl
		if not useFn then useFn = req("::/scripts/util.tl").useFn end
		return useFn(M.VANILLA_FN[kind])
	end)
	if ok and type(res) == "function" then
		cache.fns[kind] = res
		return res
	end
	errs[#errs + 1] = "useFn: " .. (ok and "not a function" or tostring(res))
	local ok2, mod = pcall(req, M.VANILLA_MODULE)
	if ok2 and type(mod) == "table" and type(mod[kind]) == "function" then
		cache.fns[kind] = mod[kind]
		return mod[kind]
	end
	errs[#errs + 1] = "ug_require: " .. (ok2 and ("no " .. kind) or tostring(mod))
	cache.failedAt[kind] = now
	warnOnce("resolve " .. kind, "cannot load the vanilla loan " .. kind .. " " .. M.VANILLA_FN[kind] .. " (" ..
		table.concat(errs, "; ") .. "): retried every " .. M.RETRY_S .. " s")
	return nil
end

-- t[i] .. t[j], nils included. Not table.unpack: the game's base/init.lua
-- replaces it with one that takes the table alone (core/plugin_guard.lua)
local function unpackN(t, i, j)
	if i > j then return end
	return t[i], unpackN(t, i + 1, j)
end

-- The prefix on an error of the vanilla script passed on from here: its
-- traceback ends in AoM's file, so the log says whose error it is.
M.VANILLA_ERROR = "vanilla loan script: "

-- an error of fn as it passes on: the prefix and the traceback taken where
-- it was raised (debug.traceback is there in the game's Lua 5.2 [measured,
-- TF3 knowledge script.md]; without it, the message alone)
local function vanillaError(err)
	local msg = M.VANILLA_ERROR .. tostring(err)
	if debug and type(debug.traceback) == "function" then
		local ok, tb = pcall(debug.traceback, msg, 2)
		if ok and type(tb) == "string" then return tb end
	end
	return msg
end

-- fn(...) with the mark's inside count raised (mark nil: not wrapped here,
-- nothing raised), lowered again also when fn raises; the error then
-- passes on with M.VANILLA_ERROR and its own traceback
local function inside(mark, fn, ...)
	if mark then mark.inside = (mark.inside or 0) + 1 end
	local res = { n = 0 }
	local function keep(...) res.n = select("#", ...); for i = 1, res.n do res[i] = select(i, ...) end end
	local ok, err = xpcall(function(...) keep(fn(...)) end, vanillaError, ...)
	if mark then mark.inside = mark.inside - 1 end
	if not ok then error(err, 0) end
	return unpackN(res, 1, res.n)
end
M.inside = inside

-- the entries of loan.script.lua
-- A loan state still empty when the update runs means initNewGame never
-- reached vanilla (its handleEvent could not be had then, M.handleEvent):
-- vanilla's update would raise on every tick (it indexes the state's
-- table, loan.script.tl 52-56). So vanilla's handleEvent gets initNewGame
-- once first, in the same count, the offers scaled. Only while time runs:
-- vanilla's update returns before the state at dt 0.
function M.update(userParams, state, dt)
	local fn = resolve("update")
	if not fn then return nil end
	local mark = ensureWrapped()
	if dt ~= 0 and state ~= nil then
		local okS, cur = pcall(function() return state:get() end)
		if okS and cur == nil then
			local init = resolve("handleEvent")
			if init then
				infoOnce("init", "loan state empty at the update: vanilla's initNewGame run first")
				inside(mark, init, userParams, state, "", "", "initNewGame", nil)
			end
		end
	end
	return inside(mark, fn, userParams, state, dt)
end

function M.handleEvent(userParams, state, src, id, name, param)
	local fn = resolve("handleEvent")
	if not fn then return nil end
	return inside(ensureWrapped(), fn, userParams, state, src, id, name, param)
end

------------------------------------------------------------------------
-- load time: the loadGameScript modifier
------------------------------------------------------------------------

function M.isLoanGs(fileName)
	if type(fileName) ~= "string" then return false end
	local name = fileName:gsub("\\", "/")
	local s, e = name:find(M.GS_PATH, 1, true)
	if not s then return false end
	-- a whole path segment: "xgame_mechanics/..." is another file
	local before = name:sub(s - 1, s - 1)
	if before ~= "" and before ~= "/" and before ~= ":" then return false end
	local rest = name:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- Whether the vanilla script and loan_util can be had where the modifier
-- runs: true, or false and why. Not pointed at us otherwise, so a game
-- where they cannot be loaded keeps vanilla's loans working.
function M.loadCheck()
	local ok, util = pcall(req, M.UTIL_MODULE)
	if not ok then return false, "cannot load " .. M.UTIL_MODULE .. ": " .. tostring(util) end
	if type(util) ~= "table" then return false, "loan_util is " .. type(util) end
	for _, name in ipairs(M.CREATORS) do
		if type(util[name]) ~= "function" then return false, "loan_util." .. name .. " is " .. type(util[name]) end
	end
	local ok2, mod = pcall(req, M.VANILLA_MODULE)
	if not ok2 then return false, "cannot load " .. M.VANILLA_MODULE .. ": " .. tostring(mod) end
	if type(mod) ~= "table" then return false, "loan.script is " .. type(mod) end
	for _, k in ipairs({ "update", "handleEvent" }) do
		if type(mod[k]) ~= "function" then return false, "loan.script." .. k .. " is " .. type(mod[k]) end
	end
	return true
end

-- The loadGameScript step: both scripts -> ours. Returns the script and
-- what happened: "wrapped", "again" (ours already), "foreign" (another
-- mod's script in either: left alone as a whole) with that reference,
-- "unresolved" with why (check failed: left as it is), or nil (not the
-- loan script). Only the two fileNames change.
-- check: a function answering true, or false and why (M.loadCheck).
function M.patch(fileName, script, check)
	if type(script) ~= "table" or not M.isLoanGs(fileName) then return script, nil end
	local own = 0
	for _, k in ipairs({ "update", "handleEvent" }) do
		local field = k .. "Script"
		local ref = type(script[field]) == "table" and script[field].fileName or nil
		if ref == M.OWN[k] then
			own = own + 1
		elseif ref ~= nil and M.VANILLA[ref] ~= k then
			return script, "foreign", ref
		end
	end
	if own == 2 then return script, "again" end
	if check then
		local ok, why = check()
		if not ok then return script, "unresolved", why end
	end
	for _, k in ipairs({ "update", "handleEvent" }) do
		local field = k .. "Script"
		local t = type(script[field]) == "table" and script[field] or {}
		t.fileName = M.OWN[k]
		script[field] = t
	end
	return script, "wrapped"
end

------------------------------------------------------------------------
-- the read-only look (D-20261130-15)
------------------------------------------------------------------------

local function monthsOf(duration)
	local d = tonumber(duration)
	if not d then return nil end
	local ok, m = pcall(function() return api.util.getDefaultMonthDuration() end)
	m = ok and tonumber(m) or nil
	if not m or m <= 0 then return nil end
	return math.floor(d / m + 0.5)
end

local function offerView(l)
	if type(l) ~= "table" then return { kind = type(l) } end
	return {
		type = l.type, amount = l.amount, percentage = l.percentage, months = monthsOf(l.duration),
		birthDay = l.birthDay, cooldownUntil = l.cooldownUntil, timesPaid = l.timesPaid,
		aomLoanFactor = l[M.FIELD_FACTOR], aomVanillaAmount = l[M.FIELD_VANILLA], aomIncomeFactor = l[M.FIELD_INCOME],
		usdInflation = l[M.USD_FIELD],
	}
end

local function list(t)
	local out = {}
	if type(t) ~= "table" then return out end
	for i, l in ipairs(t) do out[i] = offerView(l) end
	return out
end

-- What an offer made now would get and the offers in loan.gs's state, read
-- only (nothing sent, nothing wrapped): from the GUI's eval or eval --gs.
-- wrappedHere: this Lua state's loan_util carries AoM's mark (in the GUI
-- normally false: only the game script's is wrapped).
function M.inspect()
	local out = {}
	local okC, cur = pcall(M.current)
	if okC then
		out.year, out.level, out.P, out.c, out.k = cur.year, cur.level, cur.P, cur.c, cur.k
		out.why = cur.why
	else
		out.why = tostring(cur)
	end
	-- the income's numbers an offer made now would get (calcIncomeSince is
	-- read here too: a GUI eval sees the same company)
	out.incomeShare = M.INCOME_SHARE
	local okI, inc = pcall(M.incomeNow, out.P)
	if not okI then
		out.incomeWhy, out.m = tostring(inc), 1
	else
		if inc.why then out.incomeWhy = inc.why else out.income12 = { income = inc.income, months = inc.months } end
		out.target, out.base, out.m = inc.target, inc.base, inc.m
	end
	local okO, on = pcall(M.isOn)
	if okO then out.on = on end
	local all = modParams()
	out.foreign = M.foreignIn(all)
	if all == nil then out.params = "unreadable" end
	local okU, util = pcall(req, M.UTIL_MODULE)
	out.wrappedHere = okU and type(util) == "table" and type(util[M.MARK]) == "table" or false
	out.inside = out.wrappedHere and util[M.MARK].inside or nil
	local okS, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.GS_NAME)
		if e == nil then return nil end
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		return c and c.state or nil
	end)
	if not okS then
		out.state = tostring(st)
	elseif type(st) ~= "table" then
		out.state = "no state for " .. M.GS_NAME
	else
		out.offers = list(st.availableLoans)
		out.obtained = list(st.obtainedLoans)
	end
	return out
end

return M
