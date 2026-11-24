-- The towns' values the AoM window shows, read from the engine and base's
-- town scripts. GUI main thread only (aom_window.lua gui.handleEvent, which
-- the window reaches through api.gui.fireGuiScriptEvent from react events
-- and clicks): never from a recipe's render or step, where the game API is
-- restricted or runs on a worker (seen in the game 2026-11-15).
-- Each value is read in its own pcall: one that cannot be read is left out
-- (the window then drops the column), the others still show.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"

local M = {}

-- the rows are read again at most this often (seconds of application
-- time): the window asks every 2 s, and a big map has many towns
M.CACHE_SECONDS = 5

-- per GUI Lua state, rebuilt on demand
local cache = nil
local cachedAt = nil

local function base(path)
	if not ug_require then return nil end
	local ok, m = pcall(ug_require, path)
	return ok and type(m) == "table" and m or nil
end

-- seconds of application time, nil when it cannot be read (core/clock.lua)
M.now = clock.now

local function count(t)
	local n = 0
	for _ in pairs(type(t) == "table" and t or {}) do n = n + 1 end
	return n
end

-- the number of cargo types a town demands, over its three land uses
local function demands(tu, town)
	local sd = tu.getCargoSupplyDemands(town)
	local seen = {}
	for _, lu in ipairs({ "residential", "commercial", "industrial" }) do
		for _, e in ipairs(engine.vec(sd[lu])) do
			if type(e) == "table" and e.cargoTypeId ~= nil then seen[tostring(e.cargoTypeId)] = true end
		end
	end
	return count(seen)
end

-- { { id, name, level, ratings = { key = 0..1 }, demands }, ... }
function M.read()
	local list = {}
	local okL, towns = pcall(engine.entitiesWith, api.type.ComponentType.TOWN)
	if not okL then return list end
	local tu = base("::/game_mechanics/towns/town_util.tl")
	local tcu = base("::/game_mechanics/towns/town_cargo_util.tl")
	-- the towns script's state once, not once per town
	local townsState
	if tu and tu.externalGetTownsState then
		local ok, s = pcall(tu.externalGetTownsState)
		if ok then townsState = s end
	end
	for _, town in ipairs(towns) do
		local row = { id = town, name = engine.nameOf(town) }
		if tcu then
			local ok, level = pcall(function()
				return (tcu.getLevelAndFraction(tcu.getTownCargoState(town).experience))
			end)
			if ok and tonumber(level) then row.level = math.floor(level) end
		end
		if tu and townsState then
			local ok, ts = pcall(tu.getTownState, townsState, town)
			local cached = ok and type(ts) == "table" and ts.cachedRatings or nil
			if type(cached) == "table" then
				local r = {}
				for _, rating in ipairs(view.RATINGS) do
					local c = cached[rating.key]
					if type(c) == "table" and tonumber(c.value) then r[rating.key] = tonumber(c.value) end
				end
				if next(r) then row.ratings = r end
			end
		end
		if tu then
			local ok, n = pcall(demands, tu, town)
			if ok then row.demands = n end
		end
		list[#list + 1] = row
	end
	return list
end

-- the rows, from the cache while it is fresh; second result true when
-- they were read just now
function M.rows()
	local now = M.now()
	if cache and now and cachedAt and now >= cachedAt and now - cachedAt < M.CACHE_SECONDS then return cache, false end
	local ok, rows = pcall(M.read)
	cache = ok and rows or {}
	cachedAt = now
	return cache, true
end

function M.resetCache() cache, cachedAt = nil, nil end

return M
