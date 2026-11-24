-- Writes the slot resources of the industry attraction tab
-- (content/features/industry_closure/slots/attract_NN.res.lua, one
-- construction_tool per slot; industry_closure/attract_tool.lua says why
-- there are slots). Run from the repository's root:
--   luajit tools/attract_slots.lua          write the files
--   luajit tools/attract_slots.lua --check  exit 1 when one differs
local root = (arg and arg[0] and arg[0]:match("^(.-)/?tools/attract_slots%.lua$")) or "."
if root == "" then root = "." end
dofile(root .. "/tools/env.lua")(root)
local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"

local dir = root .. "/content/features/industry_closure/slots/"
local check = arg[1] == "--check"
local stale = false
for i = 1, A.SLOTS do
	local path = dir .. A.resFile(i)
	local want = A.resSource(i)
	local f = io.open(path, "rb")
	local have = f and f:read("*a") or nil
	if f then f:close() end
	if have ~= want then
		stale = true
		if check then
			print("out of date: " .. path)
		else
			local out = assert(io.open(path, "wb"))
			out:write(want)
			out:close()
			print("wrote " .. path)
		end
	end
end
if check and stale then os.exit(1) end
if not stale then print("attraction slots are up to date") end
