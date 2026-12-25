-- When the next attraction can be applied for (D-20261128-07, the spec's
-- 3.5; it replaces D-20261117-10's flat 5-year cooldown): once the
-- industry attracted last has shipped M.DEFAULT_YEARS (the setting) years
-- of its production capacity, or M.CAP_MS (5 default-calendar years,
-- the old cooldown) after it was built, whichever comes first. The first
-- attraction asks nothing; a failed (refunded) one leaves the last one as
-- it was; the last one gone (closed by the player or by vanilla) asks
-- nothing more.
--
-- What counts: the items shipped, as they are. Read once a game month
-- from the shipment a year vanilla's window shows
-- (getCargoTypeShippedPerYear, the same figure industry_upgrades' trade
-- volume reads), a twelfth of it a month; what a boost or vanilla's
-- booster adds counts too ("増えた分も数える"), unlike the trade volume of
-- the upgrades (bank.lua), which counts no more than the capacity. The
-- capacity (the built production rules a year, boosters left out) only
-- sets how much is needed; it is read once it can be (a raw industry's
-- fields come after the construction) and then kept.
-- Why the time limit: on a map without the raw industry a works needs,
-- the works can be attracted first and ships nothing until its supplier
-- is (the raw one can only be attracted once something uses its cargo,
-- D-20261119-10); a town that wants less than the capacity holds the
-- shipping down too.
-- The industry is followed by its construction's seed, as the trade
-- volume is: a rebuild (pollution control, a boost, storage) may give it
-- new ids, and the id alone would take it for gone.
-- Pure: the readings come in.
local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"

local M = {}

-- the time limit in default-calendar years (the texts' "5 years") and ms:
-- vanilla's marketing campaign's wait (a test holds the two together)
M.CAP_YEARS = 5
M.CAP_MS = cooldown.MS
M.DEFAULT_YEARS = 4
-- months credited at most for a gap between two monthly passes
M.MAX_GAP = 12

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the record of the attraction just built: { industry, seed, tag, town
-- (id), name (the town's), at (game time built), capacity (a year, nil
-- while unknown), shipped = 0, month (the game month credited last) }
function M.new(f)
	f = type(f) == "table" and f or {}
	local cap = num(f.capacity)
	return {
		industry = f.industry, seed = f.seed, tag = f.tag, town = f.town, name = f.name,
		at = num(f.at), capacity = cap and cap > 0 and cap or nil, shipped = 0, month = f.month,
	}
end

-- the items needed: years (the setting) of the capacity; nil while the
-- capacity is unknown (then only the time counts)
function M.need(prev, years)
	local cap = type(prev) == "table" and num(prev.capacity) or nil
	years = num(years) or M.DEFAULT_YEARS
	if not cap or cap <= 0 or years <= 0 then return nil end
	return cap * years
end

-- adds months of shipping at shippedPerYear (all of it, over the capacity
-- too); returns what it added (0 when unknown)
function M.credit(prev, shippedPerYear, months)
	if type(prev) ~= "table" then return 0 end
	local s, m = num(shippedPerYear), num(months)
	if not s or s <= 0 or not m or m <= 0 then return 0 end
	m = math.min(m, M.MAX_GAP)
	local add = s * m / 12
	prev.shipped = (num(prev.shipped) or 0) + add
	return add
end

-- Can the next attraction go now: open (true / false), why ("first",
-- "gone", "time", "shipped"; nil while closed), left (the items still
-- needed, rounded up; nil when the capacity is unknown), untilMs (the game
-- time the time limit ends). years: the setting. An unreadable now waits
-- nothing (it cannot be told; the first look of a new game).
function M.state(prev, now, years)
	if type(prev) ~= "table" then return { open = true, why = "first" } end
	if prev.gone then return { open = true, why = "gone" } end
	local at, t = num(prev.at), num(now)
	local untilMs = at and at + M.CAP_MS or nil
	if not at or not t or t >= untilMs then return { open = true, why = "time", untilMs = untilMs } end
	local need = M.need(prev, years)
	local shipped = num(prev.shipped) or 0
	-- (a twelfth a month adds up a hair short of a whole year)
	if need and shipped + 1e-6 >= need then return { open = true, why = "shipped", untilMs = untilMs } end
	local left = need and math.max(1, math.ceil(need - shipped - 1e-6)) or nil
	return { open = false, left = left, untilMs = untilMs }
end

return M
