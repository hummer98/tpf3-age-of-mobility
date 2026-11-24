-- Vanilla's prospections, taken out of the build menu. Pure Lua (no api).
--
-- How the menu finds them (base build 40444, gui.zip):
-- construction_react_util.getPerksProspectionDefinitions (tl:1555-1640)
-- makes one definition per company_exploration resource whose
-- requiredTags is a non-empty list (and that some industry of the
-- economy carries). forEachDefinition (tl:2777-2812) builds both the
-- build menu and the company window's rank rewards
-- (getAllCompanyDefinitions, tl:404-415) from those definitions. Unlike a
-- construction (cleaning_plant_off/plant.lua), an exploration without a
-- menuCategory is still listed as a rank reward: getAllCompanyDefinitions
-- takes every definition with company metadata, menu or not. So the
-- requiredTags go, and the menuCategory with them (the menu's "Prospecting"
-- tab then holds only what AoM puts there: the raw industries'
-- attraction, industry_closure/attract_tool.lua).
--
-- Nothing else reads an exploration (the company script runs a
-- prospection under way from its saved state: the industry types and the
-- permit key are copied into it when it starts), so a save with one under
-- way runs on.
local M = {}

M.TYPE = "company_exploration"

-- true when data would give a menu item and a rank reward
function M.listed(data)
	if type(data) ~= "table" then return false end
	return type(data.requiredTags) == "table" and next(data.requiredTags) ~= nil
end

-- A copy of data without its requiredTags and menuCategory, and whether
-- it was listed before (false: another mod or a second run hid it
-- already). nil for data that is not a table. What came in is not changed.
function M.hide(data)
	if type(data) ~= "table" then return nil end
	local had = M.listed(data)
	local d = {}
	for k, v in pairs(data) do d[k] = v end
	d.requiredTags = {}
	d.menuCategory = nil
	return d, had
end

return M
