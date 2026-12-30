-- updateScript of the big events' halls: the vanilla landmark's own, then
-- the places for visitors (site.lua). Which event it is comes with the
-- building's file (the captured params).
local kinds = require "hummer_age_of_mobility::/features/expo/kinds.lua"
local site = require "hummer_age_of_mobility::/features/expo/site/site.lua"

local function updateFn(captured, params)
	local k = kinds.byId[captured.kind]
	-- (base's useFn each time: it keeps what it has loaded)
	local vanilla = ug_require("::/scripts/util.tl").useFn(k.looks.script)
	-- a copy: vanilla writes the level into what the file captured
	return site.finish(k, vanilla(site.copy(captured), params), params)
end

function data()
	return { updateFn = updateFn }
end
