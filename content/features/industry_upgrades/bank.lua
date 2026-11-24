-- The shipping bank of the output boost (D-20261116-69, the gate of
-- D-20261115-27): what the player has carried away from an industry is
-- saved up in "years of its vanilla production capacity", and each step up
-- spends what that step needs. One bank per industry for the gated kinds,
-- the boost alone since storage left it (D-20261118-15); pollution control
-- has no gate (D-20261115-28).
--
-- What counts (read once a month, world.shipped): the cargo shipped from
-- the industry's output stocks a year, api.engine.util.stock
-- getCargoTypeShippedPerYear per output cargo type
-- (getInputsOutputsFromRules), the figure vanilla's own window shows as
-- the shipment (gui/main/industry_util.tl calcAnnualShipment, the stock
-- tendency in gui/main/cargo_util.tl). A month credits min(shipped,
-- capacity) / capacity / 12 years:
--   - the boost's cargo is delivered into input stocks, never shipped, so
--     it does not count;
--   - capacity is the industry's built production rules (world.capacity:
--     boosters left out, fields it could not place shrink them; else the
--     construction resource's), and shipping above it is not counted;
--   - while our boost runs, the shipment is divided by its factor first
--     (the game script), so the output it adds earns nothing below the
--     capacity either (vanilla's boost is a factor on the production:
--     industry_util getIndustryBoost).
-- Whether "per year" is a moving year is not known (docs: in-game check);
-- if so, the bank follows a new line with a lag of up to a year.
--
-- Saved by construction ({ [construction] = { years, seed } }): a rebuild
-- may give the industry a new construction and industry entity, so the
-- entry moves with the rebuild (the same construction, or the one with
-- the same seed: how the game script finds a rebuild) and, once a month,
-- an entry whose construction is gone (or now carries another seed: an id
-- given to another industry) moves to the construction with its seed,
-- added to what that one has saved. Spending is at the confirmed rebuild; a step down
-- or removing gives nothing back.
-- Provisional amounts (tuned in a test game): 0.5, 1, 1.5, 2, 2.5, 3 and 6
-- years for the 1st to 7th level (0 -> 6 at full shipping: 10.5 years, the
-- 7th another 6).
-- Pure: tables in, tables out.
local M = {}

-- (the boost's seven levels, D-20261117-51: on by half a year a level up
-- to the sixth, the endgame's seventh twice the sixth; storage takes the
-- first three)
M.STEPS = { 0.5, 1.0, 1.5, 2.0, 2.5, 3.0, 6.0 }
-- months credited at most for a gap between two monthly passes
M.MAX_GAP = 12

-- years a step up from `from` to `to` needs (0 for a step down)
function M.need(from, to)
	from, to = math.floor(tonumber(from) or 0), math.floor(tonumber(to) or 0)
	local n = 0
	for i = math.max(1, from + 1), to do n = n + (M.STEPS[i] or M.STEPS[#M.STEPS]) end
	return n
end

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- years credited for months of shipping at shippedPerYear against
-- capacityPerYear (0 when either is unknown or there is no capacity)
function M.credit(shippedPerYear, capacityPerYear, months)
	local s, c, m = num(shippedPerYear), num(capacityPerYear), num(months) or 1
	if not s or not c or c <= 0 or s <= 0 or m <= 0 then return 0 end
	m = math.min(m, M.MAX_GAP)
	return math.min(s, c) / c * m / 12
end

-- the years saved for a construction (0 without an entry)
function M.years(bank, con)
	local e = type(bank) == "table" and bank[tostring(con)] or nil
	return type(e) == "table" and (num(e.years) or 0) or 0
end

-- adds years (negative: spends, never below 0); keeps the seed
function M.add(bank, con, years, seed)
	local k = tostring(con)
	local e = type(bank[k]) == "table" and bank[k] or { years = 0 }
	e.years = math.max(0, (num(e.years) or 0) + (num(years) or 0))
	if seed ~= nil then e.seed = seed end
	bank[k] = e
	return e.years
end

-- The most an industry can save (D-20261116-81): what the next level up
-- needs, the largest of the gated kinds' (the boost's alone since
-- D-20261118-15; written for any number), so a kind at its top level
-- still lets another save; all at the top: 0. A level up
-- spends it and the next is saved from the trade after it.
-- steps: { { step, max } } one per gated kind; max is the highest level
-- out this year (D-20261119-11: nothing is saved for a level of a later
-- year, industry_upgrades.lua capSteps)
function M.cap(steps)
	local c = 0
	for _, x in ipairs(steps or {}) do
		local step, max = math.floor(tonumber(x.step) or 0), math.floor(tonumber(x.max) or 0)
		if step < max then c = math.max(c, M.need(step, step + 1)) end
	end
	return c
end

-- cuts an entry down to cap; returns the years cut (0 when within it)
function M.clamp(bank, con, cap)
	local e = type(bank) == "table" and bank[tostring(con)] or nil
	if type(e) ~= "table" then return 0 end
	local y, c = num(e.years) or 0, math.max(0, num(cap) or 0)
	if y <= c then return 0 end
	e.years = c
	return y - c
end

-- moves an entry to another construction (a rebuild that made a new one);
-- an entry already there is added to
function M.move(bank, from, to)
	local a, b = tostring(from), tostring(to)
	if a == b or type(bank[a]) ~= "table" then return false end
	local e = bank[a]
	bank[a] = nil
	M.add(bank, b, num(e.years) or 0, e.seed)
	return true
end

-- The monthly tidy-up. list: { { construction, seed } } every industry now;
-- busy: { [construction] = true } with a rebuild under way (left alone).
-- An entry whose construction is gone moves to the one with its seed that
-- has no entry yet, else it goes. Returns moved, dropped.
function M.carry(bank, list, busy)
	local present, bySeed = {}, {}
	for _, x in ipairs(list or {}) do
		present[tostring(x.construction)] = x.seed == nil and true or tostring(x.seed)
		if x.seed ~= nil then bySeed[tostring(x.seed)] = x.construction end
	end
	local moved, dropped = 0, 0
	local keys = {}
	for k in pairs(bank) do keys[#keys + 1] = k end
	for _, k in ipairs(keys) do
		local e = bank[k]
		local here = present[k]
		local seed = type(e) == "table" and e.seed ~= nil and tostring(e.seed) or nil
		local gone = not here or (here ~= true and seed ~= nil and here ~= seed)
		if gone and not (busy and busy[k]) then
			local to = seed and bySeed[seed] or nil
			if to ~= nil and tostring(to) ~= k then
				M.move(bank, k, to)
				moved = moved + 1
			else
				bank[k] = nil
				dropped = dropped + 1
			end
		end
	end
	return moved, dropped
end

return M
