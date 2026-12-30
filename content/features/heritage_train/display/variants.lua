-- At every load (content/mod.script.lua postRunFn, whatever the settings:
-- a display in a save needs its models also while the feature is off): adds
-- the two display variants of every train vehicle to modelRep, and hands
-- the vehicles' lengths and the variants' names to the display's updateFn,
-- in the construction's captured params, the way the base game's postRunFn
-- stores its changed stock lists (a new ScriptRef, mod.script.tl).
--
-- All vehicles, not only those on display: which ones a save's buildings
-- need is not known here, and a model added later comes too late for them.
-- Two variants of each of 135 vehicles took 0.25 s of CPU time (measured
-- 2026-12-27).
local variant = require "hummer_age_of_mobility::/features/heritage_train/display/variant.lua"
local logs = require "hummer_age_of_mobility::/core/log.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local M = {}

M.CON = "hummer_age_of_mobility::/features/heritage_train/display/heritage_display.con"

-- failures named in the log, so that a mod with a hundred odd vehicles does
-- not fill it
local NAMED = 3

-- of a Vec3f, or of a plain list
local function x(v)
	local ok, n = pcall(function() return v.x end)
	if ok and type(n) == "number" then return n end
	return v[1]
end

-- the vehicle's ends along the track; none when unreadable (layout.lua has
-- a length for that)
local function extent(rep, id)
	local ok, a, b = pcall(function()
		local e = rep.get(id).metadata.extent
		return x(e.bbMin), x(e.bbMax)
	end)
	if ok and type(a) == "number" and type(b) == "number" then return a, b end
	return nil, nil
end

-- the variant's name, and whether it was there already: postRunFn runs again
-- at a load in the same process, and an old variant is as good as a new one
local function add(rep, source, model, pose)
	local name = variant.name(model, pose)
	if not name then error("its name has no ::/", 0) end
	local id = rep.find(name)
	local reused = type(id) == "number" and id >= 0
	if not reused then
		id = rep.addAsTable(name, variant.make(source, model, pose))
		if type(id) ~= "number" or id < 0 or rep.find(name) ~= id then error("addAsTable did not add it", 0) end
	end
	rep.setVisible(id, false)
	return name, reused
end

-- { [model] = { min, max, lead, tail } } of every train vehicle, and the
-- counts. One that fails keeps its entry, without the variant's name.
function M.make(rep)
	local names = {}
	rep.forEachModelWithMetadata("railVehicle", function(name) names[#names + 1] = name end)
	table.sort(names) -- the same order in every log
	local out = {}
	local n = { vehicles = 0, made = 0, reused = 0, paths = 0, failed = {} }
	local function failed(what, err) n.failed[#n.failed + 1] = what .. ": " .. tostring(err) end
	for _, model in ipairs(names) do
		local ok, wanted, id, source = pcall(function()
			local id = rep.find(model)
			local source = rep.getAsTable(id)
			return variant.wanted(source, model), id, source
		end)
		if not ok then
			n.vehicles = n.vehicles + 1
			out[model] = {}
			failed(model, wanted)
		elseif wanted then
			n.vehicles = n.vehicles + 1
			local entry = {}
			entry.min, entry.max = extent(rep, id)
			if variant.ownPath(source) then n.paths = n.paths + 1 end
			for _, pose in ipairs(variant.POSES) do
				local done, name, reused = pcall(add, rep, source, model, pose)
				if done then
					entry[pose] = name
					if reused then n.reused = n.reused + 1 else n.made = n.made + 1 end
				else
					failed(model .. " (" .. pose .. ")", name)
				end
			end
			out[model] = entry
		end
	end
	return out, n
end

function M.handOver(vehicles)
	local rep = api.res.constructionRep
	local id = rep.find(M.CON)
	if type(id) ~= "number" or id < 0 then error("not found: " .. M.CON, 0) end
	local con = rep.get(id)
	local ref = api.type.ScriptRef.new()
	ref.fileName = con.updateScript.fileName
	ref.params = { vehicles = vehicles }
	con.updateScript = ref
end

-- raises when there is nothing to hand over; mod.script.lua catches it, a
-- load must not stop for the display's sake
function M.run()
	local rep = api and api.res and api.res.modelRep
	if rep == nil then return end
	local log = logs.named("heritage_train")
	local t0 = perf.now()
	local vehicles, n = M.make(rep)
	-- an empty list would hide every vehicle on display
	if next(vehicles) == nil then error("no train vehicle found", 0) end
	M.handOver(vehicles)
	local t1 = t0 and perf.now()
	log.info(string.format("display models of %d vehicles: %d made, %d reused, %d failed, %d with a modelPath in the table, %s", n.vehicles, n.made, n.reused, #n.failed,
		n.paths, t1 and string.format("%.2f s", (t1 - t0) / 1000000) or "time not known"))
	if #n.failed > 0 then
		log.warn("no display model, the train's own is shown: " .. table.concat(n.failed, "; ", 1, math.min(NAMED, #n.failed)) .. (#n.failed > NAMED and "; ..." or ""))
	end
end

return M
