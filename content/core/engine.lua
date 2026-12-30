-- Safe engine access shared by the features. Each helper exists because the
-- plain call failed in game; see the comment on each.
local M = {}

-- Engine lists are often userdata, and LuaJIT's ipairs/pairs pass over
-- userdata without a word (no __ipairs), so a loop sees nothing. Read by
-- index instead, every read in a pcall: a list that cannot be read comes
-- back empty rather than taking the caller down. Plain tables work too.
function M.vec(v)
	local out = {}
	if v == nil then return out end
	local n = 0
	pcall(function() n = #v end)
	for i = 1, n do
		local ok, x = pcall(function() return v[i] end)
		if ok then out[i] = x end
	end
	return out
end

-- The highest positive integer key of a table (0 for none): what
-- table.maxn gave. The game's Lua 5.2 has no table.maxn, and # of a list
-- with holes (an entry vec could not read) may stop at any hole.
function M.maxn(t)
	local n = 0
	if type(t) ~= "table" then return n end
	for k in pairs(t) do
		if type(k) == "number" and k > n and k % 1 == 0 then n = k end
	end
	return n
end

-- A list first, the work after: calling into the engine from inside
-- forEachEntityWithComponent ended the walk with "std::exception" on a big
-- save (mechanics probe, 2026-11-15). Copying the ids out keeps every engine
-- call outside the iteration.
-- Some components cannot be walked at all (LINE: "Cannot loop over this
-- component type"); lines come from api.engine.system.lineSystem.getLines.
function M.entitiesWith(kind)
	local list = {}
	api.engine.forEachEntityWithComponent(function(e) list[#list + 1] = e end, kind)
	return list
end

function M.getComp(entity, kind)
	if kind == nil then return nil end
	local ok, c = pcall(api.engine.getComponent, entity, kind)
	return ok and c or nil
end

function M.exists(entity)
	local ok, e = pcall(api.engine.entityExists, entity)
	return ok and e == true
end

function M.nameOf(entity)
	local ok, n = pcall(api.engine.util.getEntityName, entity)
	return ok and n or tostring(entity)
end

-- a cargo (resource name or id) as { name, icon } as base's windows show
-- it (cargoTypeRep: its name in the game's language, its icon); nil when
-- it cannot be read
function M.cargoInfo(c)
	local ok, info = pcall(function()
		local rep = api.res.cargoTypeRep
		local id = type(c) == "number" and c or rep.find(c)
		if id == nil or id < 0 then return nil end
		local t = rep.get(id)
		return t and { name = t.name, icon = t.icon } or nil
	end)
	return ok and info or nil
end

-- game time in ms, nil when the world cannot be read yet
function M.gameTime()
	local ok, world = pcall(api.engine.util.getWorld)
	if not ok then return nil end
	local gt = M.getComp(world, api.type.ComponentType.GAME_TIME)
	return gt and tonumber(gt.gameTime) or nil
end

return M
