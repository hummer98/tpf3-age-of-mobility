-- the tests run on the game's Lua (5.2.2), not on LuaJIT's extras:
-- tests/lua52.lua removes what the game lacks before the mod's code is read
local T = ...

-- names the game's Lua does not have, as code spells them
local GONE = T.lua52.names()
assert(#GONE >= 15, "the removed names")

T.test("the mod's code sees no LuaJIT-only or 5.1 functions", function()
	-- a chunk in the plain globals, as the mod's modules are loaded
	local get = assert(load("return function(path) local v = _G for k in path:gmatch('[^.]+') do v = v and v[k] end return v end", "=game", "t", _G))()
	for _, name in ipairs(GONE) do T.eq(get(name), nil, name) end
	T.eq(_VERSION, "Lua 5.2")
	T.eq(require "hummer_age_of_mobility::/core/engine.lua", T.engine)
	T.truthy(not pcall(require, "ffi"), "no ffi")
	T.truthy(not pcall(require, "bit"), "no bit")
	-- 5.2 functions the game has stay
	T.truthy(table.unpack and table.pack and load and math.pow and math.atan2)
	T.near(math.log(1000, 10), 3, 1e-12)
end)

T.test("test files keep the harness tools they build mocks with", function()
	T.truthy(type(newproxy) == "function" and type(setfenv) == "function")
	T.truthy(type(T.mock.userdata({})) == "userdata")
	T.eq(rawget(_G, "newproxy"), nil, "not in the globals the mod's code reads")
	T.truthy(T.lua52.removed["math.log10"])
end)

-- A call inside a pcall fails without a word (a nil function is one more
-- error), so a run can pass over it: the sources are scanned as well.
local function contentFiles()
	local out = {}
	local p = io.popen('cd "' .. T.root .. '" && find content -name "*.lua" | sort')
	for line in p:lines() do out[#out + 1] = line end
	p:close()
	return out
end

T.test("no content file calls what the game's Lua lacks", function()
	local files = contentFiles()
	T.truthy(#files > 10, "content files found")
	local bad = {}
	for _, rel in ipairs(files) do
		local f = assert(io.open(T.root .. "/" .. rel))
		local n = 0
		for line in f:lines() do
			n = n + 1
			-- comments may name them ("the game has no math.log10")
			local code = line:gsub("%-%-.*$", "")
			for _, name in ipairs(GONE) do
				-- a field or method of the same name is not it; a bare global
				-- counts when called or indexed (a local jit / bit only when
				-- just assigned). A rough net: aliases (local m = math) and
				-- "--" inside a string slip by; the run itself is the other net.
				local pat = "%f[%w_.:]" .. name:gsub("%.", "%%.")
				pat = pat .. (name:find(".", 1, true) and "%f[^%w_]" or "%s*[%(%.\"'{]")
				if code:find(pat) then
					bad[#bad + 1] = rel .. ":" .. n .. ": " .. name
				end
			end
		end
		f:close()
	end
	T.eq(table.concat(bad, "\n"), "")
end)
