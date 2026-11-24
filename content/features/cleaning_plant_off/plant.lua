-- The base cleaning plant, taken out of the build menu. Pure Lua (no api).
--
-- How the menu finds it (base build 40444, gui.zip):
-- construction_react_util.getConstructionDefinitions (tl:943-1003) skips a
-- construction without templates whose menuCategory has no category, and
-- forEachDefinition (tl:2777-2812) builds both the build menu and the
-- company window's rank rewards (getAllCompanyDefinitions, tl:404-415,
-- company_react_util.gatherSortedStaticCompanyData) from those
-- definitions. So without a menuCategory the plant is neither offered in
-- "Perks" > "Mechanics" nor listed as the rank 10 reward. AoM's own
-- buffer green relied on the same rule (a .con without menuCategory
-- stays out of the menu).
--
-- Everything else stays: the updateScript and its emission and stock
-- config, the company metadata (the permit count reads it), the HUD and
-- window scripts. A plant already in a save is a construction of this
-- file; it keeps loading and working as built.
local M = {}

-- base file, or a mod's replacement under the same path. Checked to the end
-- so that a differently named construction (..._v2.con) is left alone.
M.CON_PATTERN = "game_mechanics/emission/pollution_cleanup_facility%.con"

function M.isCleanupCon(fileName)
	if type(fileName) ~= "string" then return false end
	local s, e = fileName:find(M.CON_PATTERN)
	if not s then return false end
	local rest = fileName:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- Drops the menu entry. Returns true when there was one to drop, false
-- when the data had none (another mod hid it already), nil for odd data.
function M.hide(data)
	if type(data) ~= "table" then return nil end
	local had = type(data.menuCategory) == "table" and type(data.menuCategory.categories) == "table"
		and #data.menuCategory.categories > 0
	data.menuCategory = nil
	return had
end

return M
