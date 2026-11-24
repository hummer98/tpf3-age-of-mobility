-- The region preset (social model) and the readers other features use.
-- Pure Lua apart from readConfigDict, so runFn, the workers, the GUI and the
-- tests can all load it. The recorded region lives in era_and_region's
-- saved slice; read it with M.current(slice) / M.mix(slice, year).
local M = {}

M.REGIONS = { "europe", "north_america", "japan" }
M.DEFAULT = "europe"
M.NAMES = {
	europe = { ja = "欧州", en = "Europe" },
	north_america = { ja = "北米", en = "North America" },
	japan = { ja = "日本", en = "Japan" },
}

-- a switch moves the expectations over this many game years, not at once:
-- a jump in expected speed or pollution tolerance would hit every town on
-- the same day
M.TRANSITION_YEARS = 5

local VALID = {}
for _, r in ipairs(M.REGIONS) do VALID[r] = true end

function M.valid(r)
	return VALID[r] == true
end

-- The base game's name lists (base/content/names.zip, build 40444) by the
-- folder name the res sits in. Only three presets exist, so each list goes
-- to the one whose transport history is closest: Korea and China (late,
-- fast motorisation, rail-heavy dense cities) to Japan, Oceania (early car
-- ownership, low density) to North America. "asia" is the tropical
-- climate's default list.
M.NAME_LISTS = {
	europe = "europe", england = "europe", france = "europe", germany = "europe", italy = "europe",
	netherlands = "europe", norway = "europe", poland = "europe", portugal = "europe", russia = "europe",
	spain = "europe", sweden = "europe",
	usa = "north_america", oceania = "north_america",
	japan = "japan", korea = "japan", china = "japan", asia = "japan",
}

-- "::/names/usa/usa.names", "/names/usa/usa.names", "mymod::/names/usa/usa.names.lua"
-- -> "north_america"; nil when the list is unknown (a mod's own list)
function M.fromNameList(nameList)
	if type(nameList) ~= "string" or nameList == "" then return nil end
	local stem = nameList:match("([^/:]+)%.names$") or nameList:match("([^/:]+)%.names%.lua$") or nameList:match("([^/:]+)$")
	return stem and M.NAME_LISTS[stem:lower()] or nil
end

-- The climate's default list is what a player who never touched "Names"
-- got (dry -> usa, tropical -> asia); used when the dict has no nameList.
M.CLIMATES = { dry = "north_america", tropical = "japan", temperate = "europe", subarctic = "europe" }

function M.fromClimate(climate)
	if type(climate) ~= "string" then return nil end
	local stem = climate:match("([^/:]+)%.clima$") or climate:match("([^/:]+)%.clima%.lua$") or climate:match("([^/:]+)$")
	return stem and M.CLIMATES[stem:lower()] or nil
end

-- setting: "auto" or a region. configDict: { nameList = ..., climate = ... }
-- (nil / empty allowed). Returns region, source (a short text for the log).
function M.resolve(setting, configDict)
	if M.valid(setting) then return setting, "setting" end
	local cd = type(configDict) == "table" and configDict or {}
	local byNames = M.fromNameList(cd.nameList)
	if byNames then return byNames, "nameList " .. tostring(cd.nameList) end
	local byClimate = M.fromClimate(cd.climate)
	if byClimate then
		return byClimate, "climate " .. tostring(cd.climate) .. " (nameList " .. tostring(cd.nameList) .. ")"
	end
	return M.DEFAULT, "default (nameList " .. tostring(cd.nameList) .. ")"
end

-- The region at load time (runFn's modifiers, before any game script):
-- from era_and_region's options (ctx.optionsOf("era_and_region"); nil when
-- the feature is not in the index: "auto") and the config dict runFn got
-- (ctx.configDict, a plain table). The same rule as the game script's first
-- decision (logic.decideRegion), which records it for the save. Returns
-- region, source.
function M.atLoad(eraOptions, configDict)
	local setting = type(eraOptions) == "table" and eraOptions.region or "auto"
	return M.resolve(setting, configDict)
end

-- the keys the region is read from
local WANTED = { nameList = true, climate = true }
local MAX_ENTRIES = 256

local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

-- one entry of a pair list: { "nameList", "::/names/..." } as a table or a
-- userdata pair ([1]/[2], first/second or key/value)
local function pairOf(p)
	if p == nil then return nil end
	for _, names in ipairs({ { 1, 2 }, { "first", "second" }, { "key", "value" } }) do
		local k = try(function() return p[names[1]] end)
		local v = try(function() return p[names[2]] end)
		if type(k) == "string" and type(v) == "string" then return k, v end
	end
	return nil
end

-- the type, and for a userdata its tostring, which usually names the
-- engine's bound type (a table's address says nothing)
local function describe(v)
	if type(v) ~= "userdata" then return type(v) end
	return "userdata (" .. tostring(try(function() return tostring(v) end)) .. ")"
end

-- a short picture of what came back, for the log when nothing was read
local function shape(cd)
	local n = try(function() return #cd end)
	local first = type(n) == "number" and n > 0 and try(function() return cd[1] end) or nil
	local parts = { describe(cd), "#=" .. tostring(n) }
	if first ~= nil then
		parts[#parts + 1] = "[1]=" .. describe(first) ..
			" ([1]=" .. type(try(function() return first[1] end)) ..
			", first=" .. type(try(function() return first.first end)) ..
			", key=" .. type(try(function() return first.key end)) .. ")"
	end
	parts[#parts + 1] = "nameList=" .. type(try(function() return cd.nameList end))
	if type(cd) == "table" then
		local keys = {}
		for k, v in pairs(cd) do
			if #keys >= 4 then break end
			keys[#keys + 1] = tostring(k) .. ":" .. type(v)
		end
		parts[#parts + 1] = "keys {" .. table.concat(keys, ", ") .. "}"
	end
	return table.concat(parts, " ")
end

-- api.engine.config.getConfigDict() as a plain { nameList, climate } table.
-- The tealdef (api/engine.d.tl) promises { string : string }, but the base
-- game's own preRunFn gets the config dict as a list of pairs
-- ({{"climate", ...}, {"nameList", ...}}, base/mod.script.tl) and walks it
-- with ipairs, and a key lookup on what the game script got read nothing
-- (2026-11-15: "default (nameList nil)" on a save whose dict has a
-- nameList). So both shapes are read, the list by index (it may be a
-- userdata vector, which ipairs passes over).
-- Returns the table and how it was read ("map", "list" or "map+list", for
-- the log: the list shape is inferred from the base game, not measured).
-- Returns nil, reason, kind when neither key could be read: the api is missing,
-- the call raised or returned nil, or the dict came in a shape not read
-- here. Every game's dict has a climate (the base preRunFn takes
-- baseConfig.climate from it), so a dict without both is a misread, and a
-- misread must not record the default region for good.
function M.readConfigDict()
	if not (api and api.engine and api.engine.config and api.engine.config.getConfigDict) then
		return nil, "no api.engine.config.getConfigDict here", "api"
	end
	local ok, cd = pcall(api.engine.config.getConfigDict)
	if not ok then return nil, "getConfigDict raised: " .. tostring(cd), "raised" end
	if cd == nil then return nil, "getConfigDict returned nil", "nil" end
	local out, fromMap, fromList = {}, false, false
	-- a map: { nameList = "...", climate = "..." }
	for k in pairs(WANTED) do
		local v = try(function() return cd[k] end)
		if type(v) == "string" then out[k], fromMap = v, true end
	end
	-- a list of pairs; a key already read from the map, or earlier in the
	-- list, stays
	local n = try(function() return #cd end)
	if type(n) == "number" then
		-- a dict has a handful of entries; a bogus length must not spin
		for i = 1, math.min(n, MAX_ENTRIES) do
			local k, v = pairOf(try(function() return cd[i] end))
			if k and WANTED[k] and out[k] == nil then out[k], fromList = v, true end
		end
	end
	if out.nameList == nil and out.climate == nil then
		return nil, "no nameList or climate in " .. shape(cd), "shape"
	end
	return out, (fromMap and fromList) and "map+list" or (fromMap and "map" or "list")
end

------------------------------------------------------------------------
-- readers for other features (pass era_and_region's saved slice)
------------------------------------------------------------------------

-- the region in force now; the default when nothing is recorded yet
function M.current(slice)
	if type(slice) == "table" and M.valid(slice.region) then return slice.region end
	return M.DEFAULT
end

-- to, from, t: t = share of the new region (0 at the switch, 1 after
-- TRANSITION_YEARS). No switch in progress: to == from, t = 1.
function M.mix(slice, year)
	local to = M.current(slice)
	if type(slice) ~= "table" or not M.valid(slice.from) or slice.from == to then return to, to, 1 end
	local start, y = tonumber(slice.switchYear), tonumber(year)
	if not start or not y then return to, slice.from, 1 end
	local t = (y - start) / M.TRANSITION_YEARS
	if t >= 1 then return to, to, 1 end
	if t < 0 then t = 0 end
	return to, slice.from, t
end

-- A number per region blended by mix: values = { europe = 1, japan = 0.8, ... };
-- a region missing from values counts as values[DEFAULT].
function M.blend(slice, year, values)
	if type(values) ~= "table" then return nil end
	local to, from, t = M.mix(slice, year)
	local def = values[M.DEFAULT]
	local a, b = tonumber(values[from] or def), tonumber(values[to] or def)
	if not a or not b then return b or a end
	return a + (b - a) * t
end

-- 1913 -> 1910
function M.decade(year)
	local y = tonumber(year)
	if not y then return nil end
	return math.floor(y / 10) * 10
end

return M
