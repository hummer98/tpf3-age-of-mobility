-- Whether this game has the models behind the era popup's new-vehicle
-- lines (view.vehicleLines), and their end year: the lines list base's and
-- the official mods' vehicles (era_vehicle_models.lua), and a mod may be
-- missing or may have changed the end years. Pure Lua: the GUI script
-- (aom_window.lua) hands api.res.modelRep in, tests a stand-in.
local M = {}

-- base models tried first to learn whether the game knows the names as
-- era_vehicle_models.lua spells them ("::/vehicle/..."): if none of these
-- is found, the spelling is not the game's and nothing may be left out
M.SAMPLE = 20

-- the spellings tried for a name: as written; base's also without the
-- "::" (the base scripts name models "vehicle/..." and "/vehicle/...")
local function spellings(name)
	local rest = name:match("^::(/.+)$")
	if rest then return { name, rest:sub(2), rest } end
	return { name }
end

-- look(name) -> found (true / false; nil: cannot tell; false also for a
-- model never sold, availability.yearFrom -1), yearTo (nil when
-- not readable), cached per name (the models do not change after the
-- load); and a word for the log: "ok", or why every answer is nil ("no
-- modelRep", "find fails", "base names not found").
function M.lookup(rep, meta)
	local function unknown() return nil end
	if rep == nil or (type(rep) ~= "table" and type(rep) ~= "userdata") then return unknown, "no modelRep" end
	local function find(name)
		local ok, id = pcall(function() return rep.find(name) end)
		if not ok then return nil end
		id = tonumber(id)
		return id ~= nil and id >= 0 and id or false
	end
	-- the index of the spelling that found a model (1 = as written)
	local function findAny(name)
		local answer = false
		for i, s in ipairs(spellings(name)) do
			local id = find(s)
			if id then return id, i end
			if id == nil then answer = nil end
		end
		return answer
	end
	-- the sample: base's names in a fixed order
	local base, seen = {}, {}
	for _, m in pairs(type(meta) == "table" and meta or {}) do
		local lists = {}
		if type(m) == "table" then
			lists[1] = m.files
			for _, e in ipairs(type(m.ends) == "table" and m.ends or {}) do lists[#lists + 1] = type(e) == "table" and e.files or nil end
		end
		for _, l in ipairs(lists) do
			for _, f in ipairs(type(l) == "table" and l or {}) do
				if type(f) == "string" and f:find("^::/") and not seen[f] then seen[f] = true; base[#base + 1] = f end
			end
		end
	end
	table.sort(base)
	-- asWritten: base's names are found as written ("::/..."); only then
	-- is a mod's name ("<modId>::/...", tried only as written) not found
	-- taken as missing, else it is "cannot tell" (nil)
	local found, failed, asWritten = false, 0, false
	for i = 1, math.min(M.SAMPLE, #base) do
		local id, how = findAny(base[i])
		if id then found, asWritten = true, how == 1 break end
		if id == nil then failed = failed + 1 end
	end
	if not found then
		if failed > 0 then return unknown, "find fails" end
		return unknown, "base names not found"
	end
	local cache = {}
	local function look(name)
		if type(name) ~= "string" then return nil end
		local c = cache[name]
		if c then return c[1], c[2] end
		local id = findAny(name)
		local yearTo
		local f = id and true or id
		if f == false and not asWritten and not name:find("^::/") then f = nil end
		if id then
			local ok, y = pcall(function() return rep.get(id).metadata.availability.yearTo end)
			yearTo = ok and tonumber(y) or nil
			-- yearFrom -1: never in the shop (a hidden or test model, or AoM's
			-- planing launch while ship_rework is off and leaves its .mdl's
			-- -1 as it is): not a vehicle that comes out, so missing; an
			-- unreadable availability keeps the model found. (After the
			-- "cannot tell" above: that is for names not found, this one was.)
			local okF, from = pcall(function() return rep.get(id).metadata.availability.yearFrom end)
			if okF and tonumber(from) == -1 then f, yearTo = false, nil end
		end
		cache[name] = { f, yearTo }
		return f, yearTo
	end
	return look, "ok"
end

-- The popup's models ({ meta, look }, view.vehicleLines) for this GUI
-- state: kept from the first call that could check the names (every model
-- is loaded by then and none changes); until then made again each time,
-- with one log line per reason that every line is shown.
-- rep: api.res.modelRep or nil; loadMeta() -> era_vehicle_models.lua;
-- log: a feature log (info).
local kept, lastWhy = nil, nil

function M.current(rep, loadMeta, log)
	if kept then return kept end
	local meta = loadMeta()
	local look, state = M.lookup(rep, meta)
	local m = { meta = meta, look = look }
	if state == "ok" then
		kept = m
	elseif lastWhy ~= state then
		lastWhy = state
		if log and log.info then log.info("era popup: every new-vehicle line shown (" .. tostring(state) .. ")") end
	end
	return m
end

-- forgets what current kept (tests: a new game)
function M.reset() kept, lastWhy = nil, nil end

return M
