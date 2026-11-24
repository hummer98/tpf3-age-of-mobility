-- tools/index_add.lua: one line added to the committed index
local T = ...

local function run(name, input)
	-- not os.tmpname: that is always /tmp (T.tempDir); the folder goes even on an error
	local dir = T.tempDir("aom_tools_test")
	local ok, out = pcall(function()
		local f = assert(io.open(dir .. "/index.lua", "wb")); f:write(input); f:close()
		local p = io.popen('luajit "' .. T.root .. '/tools/index_add.lua" ' .. name .. ' < "' .. dir .. '/index.lua" 2>&1; echo "rc=$?"')
		local s = p:read("*a"); p:close()
		return s
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(out, 0) end
	local body, rc = out:match("^(.*)rc=(%d+)\n$")
	return body, tonumber(rc)
end

local EMPTY = "-- c\nreturn {\n}\n"

T.test("index_add: appends before the closing brace, keeps comments", function()
	local out, rc = run("price_index", EMPTY)
	T.eq(rc, 0); T.eq(out, '-- c\nreturn {\n\t"price_index",\n}\n')
	out = run("express", out)
	T.eq(out, '-- c\nreturn {\n\t"price_index",\n\t"express",\n}\n')
end)

T.test("index_add: already listed = unchanged; commented-out line does not count", function()
	local listed = 'return {\n\t"a",\n}\n'
	T.eq(run("a", listed), listed)
	local commented = 'return {\n\t-- "a",\n}\n'
	T.eq(run("a", commented), 'return {\n\t-- "a",\n\t"a",\n}\n')
	T.eq(run("a", 'return {\n\t"ab",\n}\n'), 'return {\n\t"ab",\n\t"a",\n}\n', "prefix of another name")
end)

T.test("index_add: bad names and a malformed index are refused", function()
	for _, bad in ipairs({ "A", "a__b", "a_", "x;rm" }) do
		local _, rc = run("'" .. bad .. "'", EMPTY)
		T.eq(rc, 2, bad)
	end
	local _, rc = run("a", "return { }")
	T.eq(rc, 2)
end)

T.test("index_add: a last entry without its comma gets one", function()
	T.eq(run("b", 'return {\n\t"a"\n}\n'), 'return {\n\t"a",\n\t"b",\n}\n')
end)
