-- Pure logic of late_level_demands: which demand stages to add to an
-- economy's townLevels2CargoInfos. No api here: it runs inside the
-- loadEconomy modifier (and in the tests).
--
-- Base facts (base 40444):
--   economy/placementparamsutil.lua getDefaultTownLevels2CargoInfos: stages
--   [0] COM + IND, [5] COM, [7] IND, [9] COM, [11] IND, nothing above.
--   game_mechanics/towns/town_growth.script.tl 291-305: on a level-up the
--   stages 0..level are counted per land use, and one cargo is added per
--   stage the town is short of; addCargo picks from every cargo category of
--   that land use not yet demanded (tier outside min/max only lowers the
--   weight), and logs "No cargo candidates for town" when none is left.
-- So a land use can usefully take as many stages as its cargo categories;
-- stages past that only produce that warning. The count includes fish,
-- which base drops from the candidates while no fishing ground produces:
-- then the last stage may log that warning once per level-up (harmless,
-- retried on the next one).
local M = {}

M.COMMERCIAL = "COMMERCIAL"
M.INDUSTRIAL = "INDUSTRIAL"

-- the engine's LandUseType numbers (cargoNeeds index - 1), in case a mod
-- writes them as numbers instead of names
local BY_NUMBER = { [0] = "RESIDENTIAL", [1] = "COMMERCIAL", [2] = "INDUSTRIAL" }

local function landUseName(v)
	if type(v) == "number" then return BY_NUMBER[v] end
	if type(v) == "string" then return v:upper() end
	return nil
end

-- cargo categories per land use: { COMMERCIAL = n, INDUSTRIAL = n }, or nil
-- when the economy has no cargoCategories table to count
function M.candidates(data)
	if type(data) ~= "table" or type(data.cargoCategories) ~= "table" then return nil end
	local n = {}
	for _, cat in pairs(data.cargoCategories) do
		if type(cat) == "table" and type(cat.landUses) == "table" then
			-- a category listing a land use twice is still one cargo
			local seen = {}
			for _, lu in ipairs(cat.landUses) do
				local name = landUseName(lu)
				if name and not seen[name] then
					seen[name] = true
					n[name] = (n[name] or 0) + 1
				end
			end
		end
	end
	return n
end

-- stages already in townLevels2CargoInfos per land use (all levels)
function M.existing(levels)
	local n = {}
	if type(levels) ~= "table" then return n end
	for _, infos in pairs(levels) do
		if type(infos) == "table" then
			for _, info in ipairs(infos) do
				local name = type(info) == "table" and landUseName(info.landUseType)
				if name then n[name] = (n[name] or 0) + 1 end
			end
		end
	end
	return n
end

-- Adds the stages in place: from level `first` every `step` levels,
-- commercial and industrial taking turns (commercial first: base ends on
-- industrial at 11). When one land use has no candidates left the other
-- takes the level; when neither has, it stops. A level that already has an
-- entry (another mod) is left alone and skipped.
-- Returns the list of { level, landUse } added and the remaining counts,
-- or nil and a reason when nothing could be planned.
-- `last` (optional, 0/nil = no limit): no stage is added above this level.
-- A `last` below `first` adds nothing (the setting is honoured, not raised).
function M.apply(data, first, step, last)
	if type(data) ~= "table" then return nil, "no data" end
	local levels = data.townLevels2CargoInfos
	if type(levels) ~= "table" then return nil, "no townLevels2CargoInfos" end
	local cand = M.candidates(data)
	if cand == nil then return nil, "no cargoCategories" end
	first, step = math.floor(tonumber(first) or 12), math.floor(tonumber(step) or 2)
	if step < 1 then step = 1 end
	last = math.floor(tonumber(last) or 0)
	if last <= 0 then last = math.huge end
	local have = M.existing(levels)
	local left = {
		[M.COMMERCIAL] = math.max(0, (cand[M.COMMERCIAL] or 0) - (have[M.COMMERCIAL] or 0)),
		[M.INDUSTRIAL] = math.max(0, (cand[M.INDUSTRIAL] or 0) - (have[M.INDUSTRIAL] or 0)),
	}
	local order = { M.COMMERCIAL, M.INDUSTRIAL }
	local turn = 1
	local added = {}
	local level = first
	-- bounded: each pass adds a stage or skips an occupied level, and the
	-- candidate counts are small; the cap only guards odd data
	for _ = 1, 200 do
		if left[M.COMMERCIAL] + left[M.INDUSTRIAL] == 0 then break end
		if level > last then break end
		if levels[level] == nil then
			local lu = order[turn]
			if left[lu] == 0 then lu = order[3 - turn] end
			levels[level] = { { landUseType = lu, minTier = 0, maxTier = 2 } }
			left[lu] = left[lu] - 1
			added[#added + 1] = { level = level, landUse = lu }
			turn = 3 - turn
		end
		level = level + step
	end
	return added, left
end

return M
