-- updateScript of the container yard (stations/water/aom_container_yard
-- .module.lua): base's large pier, then the yard's terminal and ship lane
-- (ship_rework/yard.lua says how). Runs in the Lua states that build
-- constructions, for every preview of the harbour too: it requires only
-- yard.lua (pure Lua, with table.lua) and base's script helper, and it writes a line only
-- when something went wrong (once per kind and Lua state).
local util = require "::/scripts/util.tl"
local yard = require "hummer_age_of_mobility::/features/ship_rework/yard.lua"

local PREFIX = "[AgeOfMobility] ship_rework: "

local said = {}
local function say(key, msg)
	if said[key] then return end
	said[key] = true
	local out = (log and log.message) or print
	pcall(out, PREFIX .. tostring(msg))
end

-- found on the first build, kept for the Lua state
local wrapped = nil

-- "<path>.script@a.b" without util.useFn, as clean_depot/depot.script.lua
-- loads a script (util.useFn needs loaderHelper, which other scripts of
-- this mod found missing while constructions are built; the strawberry
-- farm's useFn has worked, so this is the second try only). data() is
-- predeclared by the game: restored, never set to nil.
local function requireData(path)
	local saved = data
	if saved ~= nil then data = false end
	local ok, mod = pcall(require, path)
	local dataFn = data
	if saved ~= nil then data = saved end
	if not ok then error("cannot load " .. path .. ": " .. tostring(mod), 0) end
	if type(mod) ~= "table" and type(dataFn) == "function" then mod = dataFn() end
	return mod
end

local function loadFunction(ref)
	local path, name = tostring(ref):match("^(.-)@(.+)$")
	if not path then error("not a script reference: " .. tostring(ref), 0) end
	path = path .. ".lua"
	local v = requireData(path)
	if type(v) ~= "table" and type(package) == "table" and type(package.loaded) == "table" then
		-- required before in this state: read once more for its data()
		package.loaded[path] = nil
		v = requireData(path)
	end
	for part in name:gmatch("[^%.]+") do
		v = type(v) == "table" and v[part] or nil
	end
	if type(v) ~= "function" then error(tostring(ref) .. " not found", 0) end
	return v
end

local function findOriginal()
	local ok, fn = pcall(util.useFn, yard.VANILLA_UPDATE)
	if ok and type(fn) == "function" then return true, fn end
	local ok2, fn2 = pcall(loadFunction, yard.VANILLA_UPDATE)
	if ok2 and type(fn2) == "function" then return true, fn2 end
	return false, tostring(ok and "not a function" or fn) .. "; " .. tostring(fn2)
end

local function updateFn(captureParams, result, transform, tag, slotId, addModel, constrParams)
	if not wrapped then
		local ok, original = findOriginal()
		if not ok then
			-- without base's function the pier has no terminal at all
			say("nofn", "container yard: base's " .. yard.VANILLA_UPDATE .. " not found (" ..
				tostring(original) .. "): the yard gets no terminal")
			return
		end
		wrapped = yard.wrapUpdateFn(original, say)
	end
	return wrapped(captureParams, result, transform, tag, slotId, addModel, constrParams)
end

function data()
	return { updateFn = updateFn }
end
