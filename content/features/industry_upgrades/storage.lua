-- The storage upgrade (在庫の増強, D-20261115-44): every stock of the
-- industry x (1 + 0.5 x step), built in by a rebuild on
-- the same base as the other upgrades. No cargo, no rule and no trade
-- volume (D-20261118-15: renting more room is a convenience, not growth,
-- so it is not held back by the shipping bank of D-20261116-69): a fitting
-- cost of two years of the level's upkeep, since with neither cargo nor a
-- gate a free fitting would make it a mere monthly toggle, and the upkeep.
-- Still one level at a time (ONE_STEP). Every stock of the industry
-- grows by the level (D-20261126-27, replacing D-20261116-70: 「在庫ブー
-- スターは全在庫に効くほうが簡単」): its outputs, a processing industry's
-- inputs, a raw industry's vanilla booster cargo (tools at a coal mine; the
-- booster itself stays the owner's, no gate nor cost on it, D-20261116-50)
-- and the stocks the other upgrades add (their cargo, the raw industries'
-- food). Those are sized by the others when they are added
-- (recipe.stockSize x M.multiplier of the params' level, recipe.apply), so
-- applyTo passes over the inputs only our rules take: the result is the
-- same whichever kind is applied first (kinds.APPLY has storage first).
-- The upkeep and cost stay by the production capacity alone.
--
-- Provisional values (tuned in a test game), reasons: three steps of +50%
-- each as decided; from 1850 (no technology of an era needed). The upkeep
-- (D-20261116-74, item 4): an insurance on 5% of the capacity a step, at
-- the boost's terms (40% of the fare at 2 km): 253.3 x capacity x 0.05 x
-- step = 12.7 x capacity x step a month, the first step a third of the
-- boost's first.
-- Whether a rebuild keeps what is in the stocks is not known yet (docs:
-- in-game check).
-- Pure data and functions: no game API.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"

local M = {}

M.ID = "storage"
M.PARAM_KEY = "hummer_aom_upg_storage"
-- vanilla's input switch off drops the input stocks, the outputs are still
-- there to enlarge
M.NEEDS_INPUT = false
M.NEEDS_FACTORS = false
-- no shipping bank (D-20261118-15); older saves' banks are the boost's now
M.GATED = false
-- one level up at a time, any level down (as the boost)
M.ONE_STEP = true
M.PER_STEP = 0.5
-- the share of the capacity a step insures (D-20261116-74)
M.INSURED_SHARE = 0.05

M.STEPS = {
	{ key = "storage_1", year = 1850, name = { ja = "倉庫の増設（×1.5）", en = "Bigger stores (x1.5)" } },
	{ key = "storage_2", year = 1850, name = { ja = "倉庫の増設（×2）", en = "Bigger stores (x2)" } },
	{ key = "storage_3", year = 1850, name = { ja = "倉庫の増設（×2.5）", en = "Bigger stores (x2.5)" } },
}

function M.step(params)
	local v = type(params) == "table" and tonumber(params[M.PARAM_KEY]) or nil
	if not v then return 0 end
	v = math.floor(v) - 1
	return math.max(0, math.min(#M.STEPS, v))
end

function M.paramValue(step)
	return math.max(0, math.min(#M.STEPS, math.floor(tonumber(step) or 0))) + 1
end

function M.unlocked(year)
	year = tonumber(year)
	if not year then return 0 end
	local n = 0
	for i, s in ipairs(M.STEPS) do
		if year >= s.year then n = i end
	end
	return n
end

-- the stocks x this (any step out of range: 1)
function M.multiplier(step)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 1 end
	return 1 + M.PER_STEP * tonumber(step)
end
M.effect = M.multiplier

function M.upkeep(step, index, facts)
	local s = M.STEPS[tonumber(step) or 0]
	if not s then return 0 end
	return pollution.scaled(pollution.PER_CAPACITY_MONTH * pollution.capacityOf(facts) * M.INSURED_SHARE * tonumber(step), index)
end

-- the fitting cost of level `step`: that level's monthly upkeep x this
-- (two years, D-20261118-15; it replaces D-20261115-44's upkeep only). Not
-- refunded on removal, as the boost's
M.COST_MONTHS = 24

-- facts: { capacity, pollution } of the industry (pollution.capacityOf),
-- as the boost's cost takes them
function M.cost(step, index, facts)
	return M.upkeep(step, index, facts) * M.COST_MONTHS
end

-- no cargo
function M.cargoFor() return {} end

local function industrySub(result)
	for _, sub in ipairs(type(result) == "table" and type(result.subconstructions) == "table" and result.subconstructions or {}) do
		if type(sub) == "table" and sub.industry ~= nil then return sub end
	end
	return nil
end

-- The input positions (1-based among the input stocks, as a rule's input
-- set counts them) that only a booster rule takes: a vanilla booster's
-- cargo, not the production's (no longer left out by applyTo since
-- D-20261126-27; kept for the readers that tell them apart)
function M.boosterOnlyInputs(rules)
	local byProduction, byBooster = {}, {}
	for _, r in ipairs(type(rules) == "table" and rules or {}) do
		if type(r) == "table" then
			local into = r.booster and byBooster or byProduction
			for _, set in ipairs(type(r.input) == "table" and r.input or {}) do
				for j, n in ipairs(type(set) == "table" and set or {}) do
					if (tonumber(n) or 0) > 0 then into[j] = true end
				end
			end
		end
	end
	local out = {}
	for j in pairs(byBooster) do
		if not byProduction[j] then out[j] = true end
	end
	return out
end

-- The input positions that only rules isOurs(rule) tells ours take (the
-- stocks the other upgrades added, sized by them already, recipe.apply);
-- none without isOurs
function M.oursOnlyInputs(rules, isOurs)
	if type(isOurs) ~= "function" then return {} end
	local byOthers, byOurs = {}, {}
	for _, r in ipairs(type(rules) == "table" and rules or {}) do
		if type(r) == "table" then
			local into = isOurs(r) and byOurs or byOthers
			for _, set in ipairs(type(r.input) == "table" and r.input or {}) do
				for j, n in ipairs(type(set) == "table" and set or {}) do
					if (tonumber(n) or 0) > 0 then into[j] = true end
				end
			end
		end
	end
	local out = {}
	for j in pairs(byOurs) do
		if not byOthers[j] then out[j] = true end
	end
	return out
end

-- The step built into a construction result (in place): every stock with a
-- capacity, a vanilla booster's input too (D-20261126-27), but the inputs
-- only our rules take (isOurs: recipe.apply's; those stocks are sized with
-- the level already), replaced by a copy (the original hands out its
-- configuration's tables) with the capacity x multiplier. Returns result
-- and the number of stocks enlarged, or result, nil and why ("no
-- industry", "no stocks").
function M.applyTo(result, step, isOurs)
	local sub = industrySub(result)
	if not sub then return result, nil, "no industry" end
	local m = M.multiplier(step)
	local n = 0
	local skip = M.oursOnlyInputs(sub.rules, isOurs)
	local pos = 0
	for i, st in ipairs(type(sub.stocks) == "table" and sub.stocks or {}) do
		local cap = type(st) == "table" and tonumber(st.capacity) or nil
		local isInput = type(st) == "table" and st.type == "INPUT_STOCK"
		if isInput then pos = pos + 1 end
		if cap and cap > 0 and m > 1 and not (isInput and skip[pos]) then
			local copy = {}
			for k, v in pairs(st) do copy[k] = v end
			copy.capacity = math.floor(cap * m + 0.5)
			sub.stocks[i] = copy
			n = n + 1
		end
	end
	if n == 0 then return result, nil, "no stocks" end
	return result, n
end

-- Whether the running industry has it built in: one of its stocks holds
-- more than the stock of the same cargo in the construction's resource.
-- resStocks / liveStocks: { { id, cargoType or cargo, capacity } }. The
-- resource names its cargo, the running stock list holds CargoTypeIds:
-- world.lua puts the id on both (id), and the id is compared when there
-- is one (a name only when neither side has an id).
local function cargoKey(s)
	if s.id ~= nil then return "#" .. tostring(s.id) end
	local c = s.cargoType or s.cargo
	if type(c) == "number" then return "#" .. tostring(c) end
	return c ~= nil and pollution.short(c) or nil
end

function M.fitted(resStocks, liveStocks)
	local base = {}
	for _, s in ipairs(type(resStocks) == "table" and resStocks or {}) do
		local k = type(s) == "table" and cargoKey(s) or nil
		if k and tonumber(s.capacity) then base[k] = tonumber(s.capacity) end
	end
	for _, s in ipairs(type(liveStocks) == "table" and liveStocks or {}) do
		local k = type(s) == "table" and cargoKey(s) or nil
		local b = k and base[k] or nil
		if b and b > 0 and (tonumber(s.capacity) or 0) > b then return true end
	end
	return false
end

return M
