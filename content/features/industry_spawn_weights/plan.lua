-- Pure logic of industry_spawn_weights: the new distanceWeights of the
-- base industry types and their rewrite in an economy's placementParams.
-- No api here: it runs inside the loadEconomy modifier (and in the tests).
--
-- Base facts (base 40444, economy/placementparamsutil.lua getAllParams):
--   distanceWeights maps TOWN or a tag other industries carry (INPUT_x,
--   OUTPUT_x, TYPE_RAW) to one number, VERY_CLOSE 2 .. VERY_FAR -2: one
--   direction only (nearer is better, or farther is), so a band ("not next
--   to the town, but not far either") cannot be written. The C++ side
--   (SpawnIndustries, map_util::CreateIndustries) scores candidate spots
--   inside one town's voronoi cell with it; how it weighs the distance is
--   not visible from Lua (to be measured with the probe).
--   Raw industries all carry TYPE_RAW and weigh it VERY_FAR (coal and iron
--   SOMEWHAT_FAR): base spreads them apart on purpose. Half of the
--   processing industries weigh TOWN FAR.
-- Aim: processing that needs workers sits near towns (heavy industry is
-- kept off them less than in base); raw industries keep
-- off towns but gather with their own kind. Raw: TYPE_RAW to DONT_CARE and
-- a CLOSE weight on a tag only their own kind carries.
local M = {}

M.VERY_CLOSE = 2
M.CLOSE = 1
M.SOMEWHAT_CLOSE = 0.5
M.DONT_CARE = 0
M.SOMEWHAT_FAR = -0.5
M.FAR = -1
M.VERY_FAR = -2

local VC, C, SC, DC, SF, F, VF = M.VERY_CLOSE, M.CLOSE, M.SOMEWHAT_CLOSE, M.DONT_CARE, M.SOMEWHAT_FAR, M.FAR, M.VERY_FAR

-- which key marks "the same kind" (the mod setting, development only):
-- tag = an OUTPUT_x tag the type carries (base matches distanceWeights keys
-- against tags), type = the type's own name (base's requiredIndustryTags
-- name types, so the engine may match those too; unverified), none = no
-- rewrite at all (the vanilla weights, to compare with the probe)
M.MODE_TAG = "tag"
M.MODE_TYPE = "type"
M.MODE_NONE = "none"

-- per type: town / raw = { from, to } of TOWN / TYPE_RAW (from = base's
-- value: a value another mod changed is kept); same = the weight on the
-- same-kind key; sameTag = that key in tag mode; addTag = add sameTag to
-- the type's tags (livestock farms carry no OUTPUT tag in base; meat is
-- what they make and every climate has it. Whether the engine reads OUTPUT
-- tags for anything but the weights is not known: base removes the ones of
-- cargo a climate lacks, which meat never is). No sameTag: no tag is the
-- type's alone (oil wells share OUTPUT_CRUDE_OIL with oil platforms, sand
-- pits OUTPUT_SAND with sand excavators, both on water: a weight on it
-- would pull them to the shore), so they gather only in type mode.
M.TYPES = {
	-- heavy industry: kept a little off towns (weaker than base FAR; DONT_CARE
	-- drew steel mills too close, measured median 1469 -> 755 m), never drawn to
	-- them either (their pollution weighs on a town's rating). Glass and
	-- brick works count here: in base every processing works makes the same
	-- pollution (250 producing; cement 150), none is the lighter kind.
	bricks_works = { town = { F, SF } },
	cement_plant = { town = { F, SF } },
	chemical_plant = { town = { F, SF } },
	glass_works = { town = { F, SF } },
	oil_refinery = { town = { F, SF } },
	steel_mill = { town = { F, SF } },
	-- processing: towards the towns (workers, vanilla's worker boost)
	vehicle_factory = { town = { F, C } },
	machine_factory = { town = { DC, C } },
	tool_factory = { town = { DC, C } },
	textile_factory = { town = { DC, C } },
	weaving_mill = { town = { DC, C } },
	tire_factory = { town = { DC, C } },
	paper_mill = { town = { DC, SC } },
	saw_mill = { town = { DC, SC } },
	-- farms: a little off the towns, together with their own kind
	farm = { town = { F, SF }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_GRAIN" },
	livestock_farm = { town = { F, SF }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_MEAT", addTag = true },
	cotton_farm = { town = { F, SF }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_WOOL" },
	-- forests, plantations, mines and pits: off the towns, together
	forest = { town = { VF, F }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_LOGS" },
	rubber_farm = { town = { VF, F }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_RUBBER" },
	coal_mine = { town = { SF, F }, raw = { SF, DC }, same = C, sameTag = "OUTPUT_COAL" },
	iron_ore_mine = { town = { SF, F }, raw = { SF, DC }, same = C, sameTag = "OUTPUT_IRON_ORE" },
	quarry = { town = { VF, F }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_STONE" },
	clay_pit = { town = { VF, F }, raw = { VF, DC }, same = C, sameTag = "OUTPUT_CLAY" },
	sand_pit = { town = { VF, F }, raw = { VF, DC }, same = C },
	oil_well = { town = { VF, F }, raw = { VF, DC }, same = C },
	-- not listed, left as base has them: brewery, food_factory (TOWN
	-- CLOSE), furniture_factory, printing_press (VERY_CLOSE) and the water
	-- industries (fishing_grounds, oil_platform, sand_excavator)
}

local function sortedTypes()
	local out = {}
	for k in pairs(M.TYPES) do out[#out + 1] = k end
	table.sort(out)
	return out
end
M.sortedTypes = sortedTypes

-- the same-kind key of a type in a mode, nil when it has none
function M.sameKey(typeName, mode)
	local t = M.TYPES[typeName]
	if not t or not t.same then return nil end
	if mode == M.MODE_TYPE then return typeName end
	if mode == M.MODE_TAG then return t.sameTag end
	return nil
end

local function hasTag(tags, tag)
	if type(tags) ~= "table" then return false end
	for _, v in ipairs(tags) do
		if v == tag then return true end
	end
	return false
end

local function num(v)
	return string.format("%g", v)
end

-- one key from -> to; a value that is neither base's nor ours already is
-- another mod's: kept
local function move(dw, key, fromTo, notes, kept)
	if not fromTo then return end
	local cur = dw[key]
	if cur == fromTo[2] then return end
	if cur ~= fromTo[1] then
		kept[#kept + 1] = key .. "=" .. tostring(cur)
		return
	end
	dw[key] = fromTo[2]
	notes[#notes + 1] = key .. " " .. num(fromTo[1]) .. ">" .. num(fromTo[2])
end

-- Rewrites data.placementParams in place. Returns a report
-- { changed = { "<type>: <notes>", ... }, kept = { "<type>: ...", ... },
-- absent = n } (types of the table the economy has not), or nil, why
-- when the economy has no placementParams table. Only the types in
-- M.TYPES are touched, and in them only TOWN, TYPE_RAW, the same-kind key
-- and (livestock farms, tag mode) one tag: other mods' types and other
-- keys stay as they are.
function M.apply(data, mode)
	if type(data) ~= "table" or type(data.placementParams) ~= "table" then return nil, "no placementParams" end
	local report = { changed = {}, kept = {}, absent = 0 }
	if mode ~= M.MODE_TYPE and mode ~= M.MODE_NONE then mode = M.MODE_TAG end
	for _, name in ipairs(sortedTypes()) do
		local t = M.TYPES[name]
		local p = data.placementParams[name]
		if p == nil then
			report.absent = report.absent + 1
		elseif mode == M.MODE_NONE then
			-- counted only: the vanilla weights, to compare with
		elseif type(p) ~= "table" or type(p.distanceWeights) ~= "table" then
			report.kept[#report.kept + 1] = name .. ": no distanceWeights"
		else
			local dw = p.distanceWeights
			local notes, kept = {}, {}
			move(dw, "TOWN", t.town, notes, kept)
			move(dw, "TYPE_RAW", t.raw, notes, kept)
			local key = M.sameKey(name, mode)
			if key then
				local usable = mode == M.MODE_TYPE or hasTag(p.tags, key)
				if not usable and t.addTag and type(p.tags) == "table" then
					p.tags[#p.tags + 1] = key
					notes[#notes + 1] = "+tag " .. key
					usable = true
				end
				if not usable then
					-- base removes the tag where the climate lacks the cargo
					-- (removeTags): no key to gather on
					kept[#kept + 1] = "no tag " .. key
				elseif dw[key] == nil then
					dw[key] = t.same
					notes[#notes + 1] = key .. " " .. num(t.same)
				elseif dw[key] ~= t.same then
					kept[#kept + 1] = key .. "=" .. tostring(dw[key])
				end
			end
			if #notes > 0 then report.changed[#report.changed + 1] = name .. ": " .. table.concat(notes, ", ") end
			if #kept > 0 then report.kept[#report.kept + 1] = name .. " kept " .. table.concat(kept, ", ") end
		end
	end
	return report
end

return M
