-- cargo_base_fare's arithmetic, apart from the hooks so the tests can call
-- it directly. No price index here: the core folds price_index's [0] into
-- every item's [i] (core/dispatch.lua foldFare), so the charge becomes
-- F x the index without this feature reading it.
local M = {}

-- Vanilla's freight price per metre at the default settings, in 1900
-- money: what the boost upkeep is built on (industry_upgrades'
-- pollution.lua, 3.8 $/m). The setting's amounts are this x 250, 500 and
-- 1000 m; the charge does not follow vanilla's freight income setting
-- (a fixed amount, one setting fewer to read: D-20261216-05 plan, filled
-- point (3)).
M.RATE = 3.8
-- the base charge F in 1900 money: "0.5 km" (D-20261216-05)
M.DEFAULT_F = 1900
-- multipliers above this are counted apart (a tiny basePrice): whether
-- the engine caps a multiplier is not known, the log shows if any come
M.EXTREME = 100
-- the last items the state keeps for the readout
M.RECENT = 10
-- simEntities the state keeps to tell an item that comes a second time
-- (on another worker, or weeks later from a warehouse); kept small, the
-- whole slice is copied at every state read
M.SEEN_MAX = 256

-- x as a positive finite number, else nil
local function positive(x)
	x = tonumber(x)
	if x and x == x and x > 0 and x ~= math.huge then return x end
	return nil
end
M.positive = positive

-- The multiplier of one item: 1 + F / basePrice, so that basePrice x m =
-- basePrice + F (the charge once per item, whatever the cargo or the
-- receiver). nil (no answer, x1) when basePrice or F is not a positive
-- number, or the quotient is not finite (a denormal basePrice).
function M.multiplier(basePrice, F)
	local b, f = positive(basePrice), positive(F)
	if not b or not f then return nil end
	local m = 1 + f / b
	if m ~= m or m == math.huge then return nil end
	return m
end

return M
