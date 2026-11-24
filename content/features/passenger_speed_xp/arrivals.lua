-- Transit arrivals as base counts them for experience (town_growth.script.tl
-- OnToArriveAtDestination): the town of the target, base's tier from the
-- origin, and what base gives per arrival. Shared by passenger_speed_xp
-- (which counts them while it is on) and prosperity_xp (which counts them
-- itself only while passenger_speed_xp is off), so both rate the same
-- arrivals the same way and no arrival is counted twice.
--
-- Caches are an object the feature file makes (newCache), so each worker's
-- Lua state, and each test worker that reloads the feature file, starts
-- with empty ones: a cache here at module level would outlive them.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local res = require "hummer_age_of_mobility::/core/res.lua"

local M = {}

local TOWN_GROWTH_CONFIG = "::/game_mechanics/towns/town_growth_config.res"
local TOWN_GROWTH_NEEDLE = "game_mechanics/towns/town_growth_config.res"
-- base's town_growth_config.res expPerPersonArriveAtTown, used when the
-- resource cannot be read
M.EXP_PER_ARRIVAL_DEFAULT = 5
-- per-worker cache of building -> town: cleared when it grows past this,
-- so a rebuilt (reused) entity id is wrong for a while at most and the
-- cache stays small on big maps
M.CACHE_MAX = 20000

local function CT() return api.type.ComponentType end

function M.addStat(st, k, v)
	if st then st[k] = (st[k] or 0) + (v or 1) end
end
local addStat = M.addStat

function M.newCache()
	return { town = {}, size = 0, month = nil, neighbour = {}, lines = nil }
end

-- neighbours can change with town growth: asked again each month
function M.newMonth(cache, month)
	if cache.month ~= month then cache.neighbour, cache.month = {}, month end
end

-- MoveMode.LINES once per cache (an enum read per arrival adds up)
function M.LINES(cache)
	if cache.lines == nil then
		local ok, v = pcall(function() return api.type.enum.MoveMode.LINES end)
		cache.lines = ok and v or false
	end
	return cache.lines
end

-- engine reads, each counted in st (the reads-per-arrival in the log)
function M.comp(st, e, kind)
	addStat(st, "reads")
	return engine.getComp(e, kind)
end
local comp = M.comp

local function cacheTown(cache, b, t)
	if cache.size >= M.CACHE_MAX then cache.town, cache.size = {}, 0 end
	cache.town[b] = t
	cache.size = cache.size + 1
end

-- Town of a building: a number (base's TOWN_BUILDING.town, may be < 0),
-- false when it has no TOWN_BUILDING (industry, ...), nil when it is gone.
-- Base tells "gone" (tier 0) with entityExists, so the origin always pays
-- that read: a building torn down this month must not keep its cached
-- town. Only buildings of a town are cached; the rest are cheap to miss.
function M.townOf(cache, st, b, checkExists)
	if checkExists then
		addStat(st, "reads")
		if not engine.exists(b) then return nil end
	end
	local t = cache.town[b]
	if t ~= nil then return t end
	local tb = comp(st, b, CT().TOWN_BUILDING)
	if not tb then return false end
	local okT, town = pcall(function() return tonumber(tb.town) end)
	t = okT and town or -1
	if t >= 0 then cacheTown(cache, b, t) end
	return t
end

local function isNeighbour(cache, st, a, b)
	local key = a < b and (a .. ":" .. b) or (b .. ":" .. a)
	local v = cache.neighbour[key]
	if v == nil then
		addStat(st, "reads")
		local ok, r = pcall(function() return api.engine.util.town.isNeighbourTown(a, b) end)
		v = ok and r == true
		cache.neighbour[key] = v
	end
	return v
end

-- base's origin: coming home, the work or shop slot named by
-- lastNonResType; else the home slot
function M.originOf(sp, target)
	local ok, from = pcall(function()
		local ds = sp.destinations
		if ds[1] == target then return ds[(tonumber(sp.lastNonResType) or 0) + 1] end
		return ds[1]
	end)
	return ok and tonumber(from) or nil
end

-- base's tier: 0 same town or origin gone, 1 neighbour, 2 further, -1
-- (ignored) origin not a town building. As base, a TOWN_BUILDING with a
-- negative town is just "another town".
function M.tierOf(cache, st, from, town)
	if not from or from < 0 then return 0 end
	local ft = M.townOf(cache, st, from, true)
	if ft == nil then return 0 end
	if ft == false then return -1 end
	if ft == town then return 0 end
	return isNeighbour(cache, st, ft, town) and 1 or 2
end

-- One arrival as base rates it: town, tier, the SIM_PERSON, origin and
-- target; nil when base gives it no passenger experience (gone, not by
-- public transport, not to a town building, from an industry).
-- want(town): optional, false skips the tier reads of a town the caller
-- does not count (prosperity_xp counts only its bonus towns).
function M.classify(cache, st, person, want)
	addStat(st, "arrivals")
	local sp = comp(st, person, CT().SIM_PERSON)
	if not sp then addStat(st, "gone") return nil end
	local ok, target, mode = pcall(function() return tonumber(sp.targetOrAtEntity), sp.lastMoveMode end)
	if not ok or not target or target < 0 or mode ~= M.LINES(cache) then return nil end
	local town = M.townOf(cache, st, target, false)
	if not town or town < 0 then return nil end
	if want and not want(town) then return nil end
	local from = M.originOf(sp, target)
	local tier = M.tierOf(cache, st, from, town)
	if tier < 0 then return nil end
	return town, tier, sp, from, target
end

-- base's experience per transit arrival (before 2^tier and the town factor)
function M.expPerArrival()
	local rep = res.genericRep()
	local id = rep and res.find(rep, TOWN_GROWTH_CONFIG, TOWN_GROWTH_NEEDLE)
	local ok, v = pcall(function() return tonumber(rep.get(id).data.expPerPersonArriveAtTown) end)
	if ok and v then return v, true end
	return M.EXP_PER_ARRIVAL_DEFAULT, false
end

-- base's own factor (authority, construction bonus): a bonus scales like
-- the experience base gave. ug_require is the game's loader for base .tl
-- modules; without it x1.
function M.xpFactor(town)
	if type(ug_require) ~= "function" then return 1, false end
	local ok, f = pcall(function() return ug_require("::/game_mechanics/towns/town_util.tl").getXpFactor(town) end)
	if ok and tonumber(f) then return tonumber(f), true end
	return 1, false
end

-- base gives a stopped town no experience
function M.developing(town)
	local t = engine.getComp(town, CT().TOWN)
	local ok, v = pcall(function() return t.developmentActive end)
	return ok and v == true
end

-- raw experience (Towns/_debugAddExperience, as the mechanics probe D1
-- used): base's per-source breakdown does not show it as passenger xp
function M.send(town, amount)
	return pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "_debugAddExperience",
			{ entity = town, amount = amount }))
	end)
end

-- The integer to send now and the rest to carry, from a bonus and last
-- month's carry. The epsilon: (1.2 - 1) x 30 is 5.999..., which would send
-- 5 and carry 0.999... into next month.
function M.split(bonus, carried)
	local total = (tonumber(bonus) or 0) + (tonumber(carried) or 0)
	local amount = math.floor(total + 1e-9)
	return amount, math.max(0, total - amount)
end

return M
