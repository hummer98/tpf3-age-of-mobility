-- The trade record of an industry (decision D-20261115-27): the months in
-- the last N in which it shipped well, read once a calendar month. Pure:
-- the feature (trade_record.lua) reads the engine and saves the result;
-- this module turns readings into the record and answers questions about
-- it. Another feature asks it with (the industry upgrades' boost no
-- longer does: D-20261116-69)
--
--   local record = require "hummer_age_of_mobility::/features/trade_record/record.lua"
--   record.hasRecord(ctx.peek("trade_record"), industry, minMonths)
--
-- in a game script or GUI hook (ctx.peek is a copy of trade_record's
-- saved slice; nil while trade_record never ran, which reads as no
-- record).
--
-- A month counts when vanilla's own measure of how well an industry is
-- served reaches the threshold: productionRating x min(1, shipped /
-- output), all three per year from api.engine.util.stock (the rating
-- vanilla's automatic extension draws its chance from: 0 at 0.25, sure at
-- 0.75, industries.script). Whether "per year" is a moving window is not
-- known; the in-game check measures how fast the record falls when a line
-- stops (docs/industry_closure_check.md).
--
-- Saved per industry ({ [tostring(industry)] = flags }): flags is a string
-- of "1" (a month that counted) and "0", oldest first, at most the window
-- long. An industry without any "1" in its window is not kept (no entry =
-- no record), nor one that is gone.
local M = {}

M.DEFAULT_WINDOW = 12
M.DEFAULT_THRESHOLD = 0.5
-- what the boost asks for when it does not say: half the window
M.DEFAULT_MIN_MONTHS = 6

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- vanilla's measure; nil for an industry that makes nothing (no output)
function M.rating(production, shipped, output)
	production, shipped, output = num(production), num(shipped), num(output)
	if not production or not shipped or not output or output <= 0 then return nil end
	if shipped < 0 then shipped = 0 end
	return production * math.min(1, shipped / output)
end

local function window(w)
	w = num(w)
	if not w or w < 1 then return M.DEFAULT_WINDOW end
	return math.floor(w)
end

-- flags after `gap` months (1: the next month): the months in between (no
-- reading) count as "0", the new month as hit; cut to the window
function M.push(flags, hit, gap, win)
	win = window(win)
	flags = type(flags) == "string" and flags or ""
	gap = math.floor(num(gap) or 1)
	if gap < 1 then gap = 1 end
	if gap > win then
		flags = ""
		gap = 1
	end
	flags = flags .. string.rep("0", gap - 1) .. (hit and "1" or "0")
	if #flags > win then flags = flags:sub(#flags - win + 1) end
	return flags
end

-- months that counted in the last win months of flags
function M.count(flags, win)
	if type(flags) ~= "string" then return 0 end
	win = window(win)
	if #flags > win then flags = flags:sub(#flags - win + 1) end
	local _, n = flags:gsub("1", "")
	return n
end

-- One month's pass. prev: the saved { [key] = flags }; readings: { [key]
-- = rating, or false for an industry that exists but has no rating (no
-- output, a read that failed) }; gap: months since the last pass.
-- prevBorn / born: { [key] = the construction's timeBuilt } saved and read
-- now: an entity id the engine gave to a new industry must not inherit
-- the old one's record (a closure then an attraction), so a different
-- time drops the old flags (an unknown time on either side keeps them).
-- Returns the new table, counts { read, hits, kept }, and the born table
-- of the industries kept.
function M.pass(prev, readings, gap, win, threshold, prevBorn, born)
	prev = type(prev) == "table" and prev or {}
	prevBorn = type(prevBorn) == "table" and prevBorn or {}
	born = type(born) == "table" and born or {}
	threshold = num(threshold) or M.DEFAULT_THRESHOLD
	local out, stats, outBorn = {}, { read = 0, hits = 0, kept = 0 }, {}
	for key, r in pairs(type(readings) == "table" and readings or {}) do
		local hit = type(r) == "number" and r >= threshold
		if type(r) == "number" then stats.read = stats.read + 1 end
		if hit then stats.hits = stats.hits + 1 end
		local old = prev[key]
		local was, now = tonumber(prevBorn[key]), tonumber(born[key])
		if was and now and was ~= now then old = nil end
		local f = M.push(old, hit, gap, win)
		if M.count(f, win) > 0 then
			out[key] = f
			outBorn[key] = now or was
			stats.kept = stats.kept + 1
		end
	end
	return out, stats, outBorn
end

-- the months that counted for an industry, from trade_record's saved slice
-- (ctx.peek("trade_record")); 0 for no slice or no entry
function M.months(slice, industry)
	if type(slice) ~= "table" or type(slice.ind) ~= "table" or industry == nil then return 0 end
	return M.count(slice.ind[tostring(industry)], slice.window)
end

-- true when the industry has at least minMonths (default
-- DEFAULT_MIN_MONTHS) such months in the window
function M.hasRecord(slice, industry, minMonths)
	local need = num(minMonths) or M.DEFAULT_MIN_MONTHS
	if need < 1 then need = 1 end
	return M.months(slice, industry) >= need
end

return M
