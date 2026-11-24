-- This game's perishable cargo for the AoM window (aom_window.lua reads it
-- on the GUI main thread for the snapshot): every cargo type within
-- cargo_freshness's deadline threshold, with whether towns can demand it.
-- No api in here: the reads are handed in, so the tests call it alone.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- Whether towns can demand a cargo of this category: its economy category
-- has a land use. categories: the economy's cargoCategories (nil: not
-- read, so not known: nil). A cargo without a category, or one the
-- economy does not list (vanilla's grain has neither), is false.
function M.townDemandable(category, categories)
	if categories == nil then return nil end
	if category == nil or category == "" then return false end
	local ok, entry = pcall(function() return categories[category] end)
	if not ok or entry == nil then return false end
	local okL, lu = pcall(function() return entry.landUses end)
	if not okL or lu == nil then return false end
	return #engine.vec(lu) > 0
end

-- every perishable cargo type: { { id, seconds, name, icon, town } },
-- shortest deadline first (equal deadlines by id). rep: cargoTypeRep
-- (getAll, get); isTarget(seconds): cargo_freshness's threshold
function M.read(rep, categories, isTarget)
	local out = {}
	for id in pairs(rep.getAll()) do
		local okT, t = pcall(function() return rep.get(id) end)
		local secs = okT and t and tonumber(t.timeToDeliverInSeconds) or nil
		if isTarget(secs) then
			out[#out + 1] = { id = tonumber(id), seconds = secs, name = t.name, icon = t.icon,
				town = M.townDemandable(t.category, categories) }
		end
	end
	table.sort(out, function(x, y)
		if x.seconds ~= y.seconds then return x.seconds < y.seconds end
		return (x.id or 0) < (y.id or 0)
	end)
	return out
end

-- per GUI Lua state: kept once read whole (with the economy, so the
-- dimming is known); nil when it cannot be read
local cache = nil

-- the list, read with reads() -> rep, categories the first time
function M.current(reads, isTarget)
	if cache then return cache end
	local okR, rep, cats = pcall(reads)
	if not okR or rep == nil then return nil end
	local ok, list = pcall(M.read, rep, cats, isTarget)
	if ok and type(list) == "table" and #list > 0 and cats ~= nil then cache = list end
	return ok and list or nil
end

-- tests: forget what was read
function M.reset() cache = nil end

return M
