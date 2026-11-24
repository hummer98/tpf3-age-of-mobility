-- Makes the tests' LuaJIT look like the game's Lua: PUC Lua 5.2.2 (the
-- game binary carries "$LuaVersion: Lua 5.2.2" and _VERSION "Lua 5.2"),
-- built without the 5.1 compatibility of math.log10 at least. A function
-- LuaJIT has and the game has not let exposure_pollution_rating pass every
-- test and then fail every town in game (math.log10, 2026-11-15), so the
-- mod's code must not see such functions here either.
--
-- Removed only where the game is known to lack them: Lua 5.2.2 has no such
-- function at all, or has it only with a compatibility switch and the
-- function's name string is nowhere in the game binary (maxn, loadstring,
-- getn, ...). math.log10's name is in the binary (other C code), so its
-- proof is the game's log. Kept although unsure (see CONTRIBUTING.md): the
-- global unpack ("unpack" is there for table.unpack anyway), module /
-- package.seeall / package.loaders (their names are there).
-- Only which functions exist is matched; behaviour differences (5.2's
-- __pairs / __ipairs / __len on tables, ...) are not.
--
-- The test files themselves may still need LuaJIT's tools (newproxy for
-- userdata mocks, setfenv): they get them through their own environment,
-- see M.testEnv. The mod's code runs in the plain globals.
local M = {}

-- name -> the value removed, for the report and for the test environment
M.removed = {}

local function drop(tbl, tblName, key)
	local v = tbl[key]
	if v ~= nil then
		M.removed[tblName and (tblName .. "." .. key) or key] = v
		tbl[key] = nil
	end
end

-- 5.1 compatibility the game's 5.2 build lacks
local GONE = {
	{ math, "math", { "log10", "mod" } },
	{ table, "table", { "maxn", "getn", "setn", "foreach", "foreachi" } },
	{ string, "string", { "gfind" } },
	{ _G, nil, { "loadstring", "setfenv", "getfenv", "gcinfo", "newproxy" } },
	-- Lua 5.3 functions LuaJIT 2.1 has
	{ table, "table", { "move" } },
	{ coroutine, "coroutine", { "isyieldable" } },
	-- LuaJIT only
	{ _G, nil, { "jit", "bit" } },
	-- not in the game's mod sandbox: "attempt to call global 'rawget' (a
	-- nil value)" in the GUI and every game script worker (2026-11-16)
	{ _G, nil, { "rawget", "rawset", "rawequal", "rawlen" } },
	{ debug, "debug", { "getfenv", "setfenv" } },
}

-- every removed name as code spells it ("math.log10", "loadstring"), for
-- the source scan in tests/core/lua52_test.lua
function M.names()
	local out = {}
	for _, g in ipairs(GONE) do
		for _, key in ipairs(g[3]) do out[#out + 1] = g[2] and (g[2] .. "." .. key) or key end
	end
	return out
end

local done = false
function M.apply()
	if done then return M.removed end
	done = true
	-- what the tests saw before: the harness may still hand these out
	M.saved = {
		setfenv = setfenv, getfenv = getfenv, newproxy = newproxy, loadstring = loadstring,
		rawget = rawget, rawset = rawset, rawequal = rawequal, rawlen = rawlen,
	}
	for _, g in ipairs(GONE) do
		for _, key in ipairs(g[3]) do drop(g[1], g[2], key) end
	end
	-- require "ffi" / "bit" / "jit.util" / "table.new" ...: LuaJIT modules
	for _, name in ipairs({ "ffi", "bit", "jit", "jit.util", "jit.profile", "table.new", "table.clear", "string.buffer" }) do
		if package.preload[name] ~= nil or package.loaded[name] ~= nil then
			M.removed["require \"" .. name .. "\""] = true
			package.preload[name] = nil
			package.loaded[name] = nil
		end
	end
	_VERSION = "Lua 5.2"
	return M.removed
end

-- The environment a test file (and the mock) runs in: the globals, plus the
-- LuaJIT functions the harness uses to build mocks. Writes go to the globals
-- (a test that sets api or data sets it for the mod's code too).
function M.testEnv()
	local saved = M.saved or {}
	return setmetatable({}, {
		__index = function(_, k)
			local v = _G[k]
			if v == nil then v = saved[k] end
			return v
		end,
		__newindex = _G,
	})
end

return M
