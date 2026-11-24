-- The numbers of cargo_freshness (D-20261117-06, -53), pure Lua (no api): which
-- cargo types count, how much of the deadline is left when an item
-- arrives, the multiplier that gives, and the demand cap. The feature file
-- reads the engine and calls these, so the rules are tested on their own.
local M = {}

-- Cargo types whose deadline (the cargo file's timeToDeliverInSeconds) is
-- at most this many seconds: the perishables of vanilla (meat 900,
-- beverages / fish / vegetables 1125, grain 1286; the next one, fabric and
-- others, is 1500). A mod's cargo is judged by the same number, so a mod's
-- fresh produce counts and its ore does not (an oil delivery that
-- comes early pleases no shipper).
M.MAX_DEADLINE_SECONDS = 1286

-- the provisional curve (tuned in a test game, D-20261117-06)
M.DEFAULT_MAX = 1.3
M.DEFAULT_FULL_AT = 0.5

function M.isTarget(deadlineSeconds)
	local d = tonumber(deadlineSeconds)
	return d ~= nil and d > 0 and d <= M.MAX_DEADLINE_SECONDS
end

-- The share of the allowed time still left at arrival, 0..1, and whether
-- the deadline had passed (true: late, the share is 0). now, since (when
-- the clock started: SIM_CARGO.pickupTime, the item put on a vehicle,
-- D-20261117-53) and the extension in ms of game time, deadlineMs the
-- deadline in ms. Counting from the pickup and not from startTime (when
-- the item was made) rewards the transport, not the time an item sat at
-- the station: an item made long ago but carried fast still earns.
-- nil when the numbers cannot give a share (missing; 0, taken as "never
-- set": base's SimCargo does not say, and a real pickup at game time 0
-- would only lose one bonus; a start in the future: a clock in other
-- units would show here), and such an item is counted, not rewarded.
-- The allowed time is the deadline plus the item's extension (a duration,
-- "extra time to deliver the cargo" in base's SimCargo, not a time stamp,
-- so it adds the same whatever the clock counts from), so the share is of
-- that whole.
function M.remaining(now, since, extension, deadlineMs)
	now, since, deadlineMs = tonumber(now), tonumber(since), tonumber(deadlineMs)
	local ext = math.max(0, tonumber(extension) or 0)
	if not now or not since or not deadlineMs or deadlineMs <= 0 then return nil end
	if since <= 0 then return nil end
	local age = now - since
	if age < 0 then return nil end
	local allowed = deadlineMs + ext
	local left = allowed - age
	if left < 0 then return 0, true end
	return math.min(1, left / allowed), false
end

-- The multiplier for a share left: x1 at 0 (and when late: no penalty, no
-- reward), rising in a straight line to max at fullAt and above. max <= 1
-- gives 1 (the setting "none").
function M.multiplier(share, max, fullAt)
	max = tonumber(max) or M.DEFAULT_MAX
	fullAt = tonumber(fullAt) or M.DEFAULT_FULL_AT
	share = tonumber(share)
	if not share or share <= 0 or max <= 1 then return 1 end
	if fullAt <= 0 or share >= fullAt then return max end
	return 1 + (max - 1) * share / fullAt
end

-- Whether one more item of a town and cargo type is inside the month's
-- demand: used = items counted this month so far, demand = base's demand
-- figure (nil: could not be read), factor = the setting (0: no cap). An
-- unreadable demand is no cap (if the game cannot tell, so be it); a
-- town with no demand for the type has 0 and gets no reward.
function M.inDemand(used, demand, factor)
	factor = tonumber(factor) or 1
	if factor <= 0 then return true end
	demand = tonumber(demand)
	if demand == nil then return true end
	return (tonumber(used) or 0) < demand * factor
end

-- base's experience for one cargo item before the town factor:
-- expPerCargoItemToTown x round(2^tier) (town_growth.script.tl
-- addExperience)
function M.baseXp(expPerItem, tier)
	tier = tonumber(tier)
	if not tier then return 0 end
	return (tonumber(expPerItem) or 0) * math.floor(2 ^ tier + 0.5)
end

-- the bin of a share in the month line: 1 late, 2..5 the quarters left
M.BINS = { "late", "0-25%", "25-50%", "50-75%", "75-100%" }
function M.bin(share, late)
	if late then return 1 end
	local s = tonumber(share) or 0
	return math.min(5, 2 + math.floor(s * 4))
end

return M
