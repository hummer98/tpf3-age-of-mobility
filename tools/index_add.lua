-- Reads features/index.lua on stdin, writes it with "<name>" added before
-- the closing brace (unchanged when listed already). Used by
-- commit_feature.sh to add exactly one line to the committed index, not
-- the lines other people have in the working tree.
--   luajit tools/index_add.lua <name> < index.lua > new_index.lua
local name = arg[1]
if not name or not name:match("^[a-z][a-z0-9_]*$") or name:find("__", 1, true) or name:sub(-1) == "_" then
	io.stderr:write("index_add: bad feature name: " .. tostring(name) .. "\n")
	os.exit(2)
end
local text = io.read("*a")
local quoted = '"' .. name .. '"'
for line in text:gmatch("[^\n]*") do
	-- a commented-out line does not count as listed
	if line:match("^%s*" .. quoted:gsub("%p", "%%%0") .. "%s*,") then
		io.write(text)
		return
	end
end
local head, tail = text:match("^(.*\n)(}%s*)$")
if not head then
	io.stderr:write("index_add: index.lua must end with a line holding only '}'\n")
	os.exit(2)
end
-- the last entry may lack its comma (allowed in Lua, easy to leave after
-- reordering by hand); without one the added line would not parse
head = head:gsub('("[%w_]+")(%s*\n)$', "%1,%2")
io.write(head .. "\t" .. quoted .. ",\n" .. tail)
