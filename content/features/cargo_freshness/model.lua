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

-- Whether one more item of a town and cargo type is inside the demand:
-- used = items rewarded in the last WINDOW months so far (this month's
-- included), demand = base's demand figure (nil: could not be
-- read), factor = the setting (0: no cap). An unreadable demand is no cap
-- (if the game cannot tell, so be it); a town with no demand for the type
-- has 0 and gets no reward.
function M.inDemand(used, demand, factor)
	factor = tonumber(factor) or 1
	if factor <= 0 then return true end
	demand = tonumber(demand)
	if demand == nil then return true end
	return (tonumber(used) or 0) < demand * factor
end

-- The months the cap counts over (D-20261129-16): base's demand is a
-- year's items (measured: 12 months of deliveries came to 1.0-1.6 times
-- it), so a monthly count against it let 12 times the demand earn. The
-- count is a ring of months, the month being judged and the 11 before it;
-- before 12 months have passed it is what has gathered, not scaled up.
-- Only items that got a reward count (a surcharge or experience): late
-- items using up the cap would leave a line made faster unrewarded for
-- up to 11 months, against what the bonus is for.
M.WINDOW = 12

-- a saved count as a number: nan, inf and negatives (a broken save) and
-- anything not a number count nothing
function M.count(v)
	v = tonumber(v)
	if not v or v ~= v or v <= 0 or v == math.huge then return 0 end
	return v
end
local count = M.count

-- items[town][cargo] of the closed months in hist inside the window of
-- month (month - WINDOW < m <= month: the month itself only when it is
-- closed already, as for a worker still on it; hist never holds the open
-- month, so that is never counted twice). hist is the saved list { { m = month, paid = { [town]
-- = { [cargo] = n } } }, ... }; anything else in it is skipped.
function M.windowCounts(hist, month)
	local out = {}
	month = tonumber(month)
	if type(hist) ~= "table" or not month then return out end
	for _, e in ipairs(hist) do
		local m = type(e) == "table" and tonumber(e.m) or nil
		if m and m <= month and m > month - M.WINDOW and type(e.paid) == "table" then
			for t, list in pairs(e.paid) do
				if type(list) == "table" then
					for c, n in pairs(list) do
						local k = count(n)
						if k > 0 then
							out[t] = out[t] or {}
							out[t][c] = (out[t][c] or 0) + k
						end
					end
				end
			end
		end
	end
	return out
end

-- hist with month m's counts (paid) put in, keeping only the months that
-- can still count for month now and later (now - WINDOW < m' < now; a
-- month at or after now, from a clock that went back, is dropped as well).
-- A new list; entries that are not { m = number, paid = table } go.
function M.pushMonth(hist, m, paid, now)
	now = tonumber(now)
	local out = {}
	local function keep(x) return x and now and x < now and x > now - M.WINDOW end
	for _, e in ipairs(type(hist) == "table" and hist or {}) do
		local em = type(e) == "table" and tonumber(e.m) or nil
		if keep(em) and em ~= tonumber(m) and type(e.paid) == "table" then out[#out + 1] = e end
	end
	m = tonumber(m)
	if keep(m) then
		local clean = {}
		for t, list in pairs(type(paid) == "table" and paid or {}) do
			if type(list) == "table" then
				for c, n in pairs(list) do
					local k = count(n)
					if k > 0 then
						clean[t] = clean[t] or {}
						clean[t][c] = k
					end
				end
			end
		end
		if next(clean) ~= nil then out[#out + 1] = { m = m, paid = clean } end
	end
	table.sort(out, function(a, b) return a.m < b.m end)
	return out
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
