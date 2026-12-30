-- The big events: an offer to a town, a hall to build, a year open, an end.
-- One row each; the rules (logic.lua), the saved state, the hall's building
-- and the build menu's item all go by the row. Another one is another row
-- here, its numbers in tuning.lua, its texts in words.lua (<id>_place_name
-- ...) and its two resource files (site/<id>_site.con.lua,
-- <id>_tool.res.lua).
local tuning = require "hummer_age_of_mobility::/features/expo/tuning.lua"

local M = {}

local ROOT = "hummer_age_of_mobility::/features/expo/"

M.LIST = {
	{
		id = "expo",
		tuning = tuning.expo,
		-- the building's file: saved with it, never to be renamed. No
		-- "::/landmarks" in it: the game's achievements count by that
		con = ROOT .. "site/expo_site.con",
		-- the vanilla landmark it looks like
		looks = {
			script = "::/landmarks/opera_house/opera_house.script@updateFn",
			folder = "::/landmarks/opera_house/",
			levels = 4,
			ground = "::/landmarks/opera_house/opera_house_fill.gtex",
			icon = "::/landmarks/opera_house/opera_house.tga",
			preview = "::/landmarks/opera_house/opera_house_preview.tga",
			sound = "::/landmarks/opera_house/sound/selected_opera_house.wav",
			-- where people go in, in the building's own coordinates
			-- (opera_house.script.lua, the first point of "entrance")
			entrance = { -0.05, -65 },
		},
		-- the reason the town's reputation is taken with: one of our own,
		-- the town window lists none for it
		penalty = "Expo",
		-- its place in the build menu's tab (place_tool.lua)
		order = 2100,
	},
	{
		id = "games",
		tuning = tuning.games,
		con = ROOT .. "site/games_site.con",
		looks = {
			script = "::/landmarks/arena/arena.script@updateFn",
			folder = "::/landmarks/arena/",
			levels = 4,
			-- (its script names a ground of its own for each stage)
			ground = nil,
			-- as vanilla's own file for it says: it shapes the ground itself
			customTerrain = true,
			icon = "::/landmarks/arena/arena.tga",
			preview = "::/landmarks/arena/arena_preview.tga",
			sound = "::/landmarks/arena/sound/selected_arena.wav",
			entrance = { 0, -80 },
		},
		penalty = "Games",
		order = 2101,
		-- not to the town that has accepted this other one before
		notWhere = "expo",
	},
}

M.byId = {}
for _, k in ipairs(M.LIST) do M.byId[k.id] = k end

-- the kind whose hall a construction's file name is; nil for none
function M.ofFile(fileName)
	if type(fileName) ~= "string" then return nil end
	for _, k in ipairs(M.LIST) do
		if fileName == k.con then return k end
	end
	return nil
end

return M
