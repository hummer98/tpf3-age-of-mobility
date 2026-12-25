-- The industry upgrades on the shared base (wrap.lua, world.lua, the game
-- script's rebuild queue, the window card): each kind has its own
-- construction param (PARAM_KEY, 1-based step), its steps (STEPS: name,
-- year, ...) and step(params) / paramValue(step) / unlocked(year) / cost /
-- upkeep / effect(step) (the number the card shows), and cargoFor(step,
-- stocks, params, ctx) -> cargo list (and, for pollution control's
-- substitutes, the share of the amount each asks, pollution.pick) when
-- its steps take cargo (recipe.apply adds them; ctx: the industry,
-- recipe.context), or
-- applyTo(result, step, isOurs) when it changes the result itself
-- (storage; isOurs tells the rules of ours, recipe.isAnyOurs).
-- Flags: NEEDS_INPUT (nothing to add with vanilla's input switched off),
-- NEEDS_FACTORS (works through emission_factors), GATED (a step up spends
-- the industry's shipping bank, D-20261116-69: bank.lua, one bank for all
-- gated kinds; the boost only since D-20261118-15), ONE_STEP (by level:
-- one level up at a time, any level down; every kind since D-20261201-11).
--   pollution  pollution control (D-20261116-51), no gate (D-20261115-28)
--   boost      output boost, a vanilla booster (D-20261115-55)
--   storage    bigger stocks, no cargo and no gate, a fitting of two
--              years' upkeep (D-20261115-44, D-20261118-15)
-- Our boosters are told apart by their boostFactor: pollution control
-- 0.01..0.05 (recipe.isOurs), the boost by a mark in its boostFactor
-- (boost.isOurs); vanilla's are round (0.5 to 1.5), Industry Upgrades'
-- order booster 0.001.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"

local M = {}

-- the card's order
M.LIST = { pollution, boost, storage }
-- the order the wrapper builds them in: storage first (it enlarges every
-- stock, D-20261126-27; the others size theirs with its level, so the
-- result does not depend on this place, recipe.apply); the boost
-- before pollution control, as its cargo is fixed by the group and
-- pollution control is the one to keep clear of the other's
-- (D-20261120-26 item 3). The cargo itself no longer depends on the order:
-- both choose by the industry's own stocks, pollution control passing
-- over every level of the boost's (choice.lua)
M.APPLY = { storage, boost, pollution }
M.BY_ID = {}
for _, k in ipairs(M.LIST) do M.BY_ID[k.ID] = k end

-- every kind's step of a construction's params: { [id] = step }
function M.steps(params)
	local out = {}
	for _, k in ipairs(M.LIST) do out[k.ID] = k.step(params) end
	return out
end

-- whether any step is fitted
function M.any(steps)
	for _, v in pairs(type(steps) == "table" and steps or {}) do
		if (tonumber(v) or 0) > 0 then return true end
	end
	return false
end

return M
