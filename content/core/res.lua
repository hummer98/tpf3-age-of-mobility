-- Lookups in the engine's resource repositories (api.res.*Rep), shared by
-- the features that patch a generic .res config in postRunFn. Never call
-- these from runFn: genericRep there froze the simulation (2026-11-15).
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- api.res.genericRep, or nil when api or the repository is not there (the
-- feature files are also read where api is missing, e.g. runFn and tests)
function M.genericRep()
	return api and api.res and api.res.genericRep or nil
end

-- Id of a resource in rep (e.g. api.res.genericRep), or nil.
--   name:     the name base uses, tried first with rep.find
--   needle:   plain substring the resource name must contain, for the scan
--             when find misses; getName may spell the name differently from
--             what find takes (with or without "::/" and ".lua"), and a mod
--             may ship the file under its own prefix
--   typeName: resource type scanned (default "game_script_config")
-- Every engine call is in a pcall, so a raising rep reads as "not found".
-- The scan list may be userdata (ipairs would see nothing): engine.vec.
function M.find(rep, name, needle, typeName)
	if rep == nil then return nil end
	local ok, id = pcall(function() return rep.find(name) end)
	if ok and type(id) == "number" and id >= 0 then return id end
	if type(needle) ~= "string" or needle == "" then return nil end
	local okFns, getAll, getName = pcall(function() return rep.getAllOfType, rep.getName end)
	-- nil only, not a type check: the engine's calls are callable values
	-- whose type() may be "table" (measured for api.engine's in the GUI,
	-- 2026-11-26; not measured in postRunFn, where this runs); both are
	-- called in pcall below
	if not okFns or getAll == nil or getName == nil then return nil end
	local okAll, ids = pcall(getAll, typeName or "game_script_config", true)
	if not okAll or ids == nil then return nil end
	-- maxn, not ipairs: an unreadable entry leaves a hole in the copy
	local list = engine.vec(ids)
	for i = 1, engine.maxn(list) do
		local cand = list[i]
		if cand ~= nil then
			local okName, n = pcall(getName, cand)
			if okName and n ~= nil and tostring(n):find(needle, 1, true) ~= nil then return cand end
		end
	end
	return nil
end

return M
