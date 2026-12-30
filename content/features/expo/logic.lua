-- The big events' rules, no game call in here: when the offer comes and to
-- which town, how the saved record of one is made usable, what the hall
-- lets in. Months are the calendar's, counted from year 0 (year * 12 +
-- month - 1), so that they follow the calendar speed as the papers' dates do.
--
-- A record's phase only goes forward, which is what makes an event happen
-- once a game:
--   wait       the offer comes in the month offerAt
--   offer      a town asks; accepted or turned down until answerMonths later
--   prep       accepted: the hall is to be complete by the month opensAt
--   open       visitors come, until the month closesAt
--   closed     it is over, with its figures (how: "time", or "removed" when
--              the hall was)
-- or offer -> declined (how: "player" / "silence"), prep -> cancelled (the
-- hall was not complete), wait -> none (the years are over)
local M = {}

M.PHASES = { wait = true, offer = true, prep = true, open = true, closed = true, declined = true, cancelled = true, none = true }

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
M.finite = finite

-- a month's number as the year and the month of it
function M.ym(month)
	if not finite(month) then return nil end
	return { y = math.floor(month / 12), m = month % 12 + 1 }
end

local function lastMonth(k) return k.tuning.offerTo * 12 + 11 end

-- The record of an event nobody has heard of yet, in the month the feature
-- first runs. draw(n): a whole number from 1 to n
function M.start(k, month, draw)
	local from = math.max(k.tuning.offerFrom * 12, month)
	local n = lastMonth(k) - from + 1
	if n < 1 then return { phase = "none" } end
	return { phase = "wait", offerAt = from + draw(n) - 1 }
end

-- whether the offer cannot come any more
function M.late(k, month) return month > lastMonth(k) end

-- The towns the offer may go to. towns: every town, { id, residents,
-- develops, recorded (it has a growth record) }. The ranks are counted over
-- all of them; then those that cannot grow are left out, and the town taken
-- (nil: none; M.taken)
function M.candidates(k, towns, taken)
	local t, out = k.tuning, {}
	if #towns < t.minTowns then return out end
	local order = {}
	for i, x in ipairs(towns) do order[i] = x end
	table.sort(order, function(a, b)
		if a.residents ~= b.residents then return a.residents > b.residents end
		return a.id < b.id
	end)
	for i = t.rankFrom, math.min(t.rankTo, #order) do
		if order[i].develops and order[i].recorded and order[i].id ~= taken then out[#out + 1] = order[i].id end
	end
	return out
end

local ACCEPTED = { prep = true, open = true, closed = true, cancelled = true }

-- the town that has accepted the event k's offer does not go to a second
-- time (kinds.lua notWhere); records: every kind's, by its id
function M.taken(k, records)
	local rec = k.notWhere and records[k.notWhere]
	return rec and ACCEPTED[rec.phase] and rec.town or nil
end

-- n: which offer of this game it is, from 1; only a test makes a second one
function M.offer(k, town, name, month, n)
	return { phase = "offer", town = town, townName = name, offered = month, opensAt = month + k.tuning.prepareMonths, n = n or 1 }
end

-- what the hall takes in: open while the event is, cars: a test lets them in
-- after: it is over (called off: as before it, whoever completes the hall)
function M.wants(rec)
	local open = rec.phase == "open"
	return { open = open, after = rec.phase == "closed", cars = open and rec.cars == true }
end

-- the visitors not yet turned into experience
function M.owed(rec)
	if rec.phase ~= "open" and rec.phase ~= "closed" then return 0 end
	return math.max(0, rec.visitors - rec.paid)
end

-- arrivals: { [mode] = how many }; returns how many in all
function M.arrive(rec, arrivals)
	local sum = 0
	for mode, n in pairs(arrivals) do
		rec.modes[mode] = (rec.modes[mode] or 0) + n
		sum = sum + n
	end
	rec.visitors = rec.visitors + sum
	return sum
end

-- how long the site takes to use up its materials at the least, in years of
-- the game's clock. factor: the difficulty's landmarkResources;
-- productivity: what share of the rules' speed the game lets it have
function M.buildYears(k, factor, productivity)
	local t, worst = k.tuning, 0
	for _, m in ipairs(t.materials) do
		worst = math.max(worst, math.floor(m.amount * factor) / (t.batch * t.cycles * productivity))
	end
	return worst
end

local function count(v) return finite(v) and v >= 0 and v or 0 end

local NEEDS = {
	wait = { "offerAt" }, offer = { "town", "offered", "opensAt" }, prep = { "town", "opensAt" },
	open = { "town", "closesAt" },
}

-- A saved record made usable; nil for none. One that lacks what its phase
-- goes by is over: starting again could bring the event a second time. A
-- phase nobody knows is left alone, nothing is done in it
function M.clean(rec)
	if type(rec) ~= "table" or type(rec.phase) ~= "string" then return nil end
	for _, key in ipairs(NEEDS[rec.phase] or {}) do
		if not finite(rec[key]) then return { phase = "none" } end
	end
	if rec.phase == "open" or rec.phase == "closed" then
		rec.visitors, rec.paid, rec.xp = count(rec.visitors), count(rec.paid), count(rec.xp)
		if type(rec.modes) ~= "table" then rec.modes = {} end
	end
	-- (saves of the first development builds: an event that was over waited
	-- some seconds for its closing, and those counted too late were kept)
	local ending = rec.ending
	if rec.phase == "open" and type(ending) == "table" and finite(ending.month) then rec.closesAt = math.min(rec.closesAt, ending.month) end
	rec.ending, rec.late = nil, nil
	if not finite(rec.sentAt) then rec.sentAt = nil end
	rec.tries = count(rec.tries)
	if rec.tries == 0 then rec.tries = nil end
	return rec
end

return M
