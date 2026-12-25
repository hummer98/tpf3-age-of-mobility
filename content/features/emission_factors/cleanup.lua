-- Removes from the real emissions state the records that an earlier
-- AoM wrote there (D-20261211-01, its addendum 1). On build 40459 the
-- vanilla update wrote the mod's view back with state:set(), so a save
-- played then holds the mod's factors as vanilla eco levels: the industry
-- window shows them as greenified. The pollution itself is not touched
-- here (the wrapper hands the update the mod's view either way).
--
-- Which records are the mod's, from the levels alone:
--   - vanilla writes level 1 only (emissions.script.tl 297, build 40459,
--     MakeGreen), and a pre-version-2 save's levels are copied as they are,
--     integers by their type (emission_legacy_util.tl 19-39);
--   - the mod wrote (1 - f) / emissionReductionPerEcoLevel (factors.level)
--     for factors that are products of measures, boosts and ratios
--     (industry_upgrades recipe.factor), so the level is a fraction
--     (0.5556 for x0.5) or below 0 (f > 1); only f = 1 - 0.9k (in practice
--     0.1, e.g. advanced 0.15 x 4/6) gives a whole level, which cannot be
--     told from vanilla's and stays;
--   - no other mod in the mod.io cache writes ecoLevels (2026-12-11).
-- So: a level below 0 or not a whole number is the mod's. A positive whole
-- number, 0, and anything not shaped like a record stay (when in doubt,
-- keep: removing cannot be undone). The mod's factors of today are not
-- asked: a factor gone since (the test setting off, a measure that ran
-- out) leaves the same kind of record.
--
-- Run from the wrapped update (wrap.lua M.update) with the real state, the
-- same state:set() the vanilla update used for the overwrite. Writes only
-- when such a record is there, so a new game or a clean save is never
-- written; done once per Lua state after a read finds nothing (left).
-- version and normalizeEmissionsOnProductivity go back as they were read;
-- normalize.lua sets them, on a later call (one write per call).
local logs = require "hummer_age_of_mobility::/core/log.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"

local M = {}

M.ID = "emission_factors"

-- writes per Lua state before giving up (a write that does not stick
-- would otherwise come back every tick)
M.MAX_WRITES = 3

-- What this Lua state removed: { removed = n, industries = { ... },
-- kept = { { industry, level, reason } }, at = os.time() }, nil while it
-- removed nothing. Only in the Lua state that ran the update.
M.last = nil

local function finite(x)
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Why a record stays, or nil when it is the mod's (removed).
function M.reason(rec)
	if type(rec) ~= "table" or type(rec[1]) ~= "table" then return "not a record" end
	local level = rec[2]
	if not finite(level) then return "level not a number" end
	if level < 0 then return nil end
	if level % 1 ~= 0 then return nil end
	if level == 0 then return "level 0" end
	return "whole level (vanilla greenify)"
end

-- ecoLevels split: aom = { keys of the mod's records, sorted },
-- kept = { { industry = key, level = .., reason = .. } }.
function M.classify(ecoLevels)
	local aom, kept = {}, {}
	if type(ecoLevels) ~= "table" then return aom, kept end
	for k, rec in pairs(ecoLevels) do
		local why = M.reason(rec)
		if why == nil then
			aom[#aom + 1] = k
		else
			kept[#kept + 1] = { industry = k, level = type(rec) == "table" and rec[2] or rec, reason = why }
		end
	end
	local function key(x) return tonumber(x) or math.huge end
	table.sort(aom, function(a, b) return key(a) < key(b) end)
	table.sort(kept, function(a, b) return key(a.industry) < key(b.industry) end)
	return aom, kept
end

-- Removes the mod's records from a state table in place. Returns the
-- removed keys and the kept list; nothing changes when ecoLevels is absent.
function M.strip(simState)
	if type(simState) ~= "table" then return {}, {} end
	local aom, kept = M.classify(simState.ecoLevels)
	for _, k in ipairs(aom) do simState.ecoLevels[k] = nil end
	return aom, kept
end

-- One step for a Lua state; c: that state's cache table (wrap's). Reads
-- the real state; writes it back only without the mod's records. Returns
-- true when it wrote.
function M.step(state, c)
	if c.done then return end
	local ok, st = pcall(function() return state:get() end)
	if not ok then
		c.done = true
		logs.say(M.ID .. ": WARNING cannot read the emissions state to remove the mod's old records: " .. tostring(st))
		return
	end
	if type(st) ~= "table" or type(st.ecoLevels) ~= "table" then
		c.done = true
		return
	end
	local aom, kept = M.classify(st.ecoLevels)
	if #aom == 0 then
		c.done = true
		return
	end
	c.writes = (c.writes or 0) + 1
	if c.writes > M.MAX_WRITES then
		c.done = true
		logs.say(M.ID .. ": WARNING the mod's old records are still in the emissions state after " ..
			M.MAX_WRITES .. " writes: " .. #aom .. " left")
		return
	end
	for _, k in ipairs(aom) do st.ecoLevels[k] = nil end
	local okSet, err = pcall(function() state:set(st) end)
	if not okSet then
		c.done = true
		logs.say(M.ID .. ": WARNING cannot write the emissions state: " .. tostring(err))
		return
	end
	local ids = {}
	for i, k in ipairs(aom) do
		if i > 10 then ids[#ids + 1] = "..."; break end
		ids[#ids + 1] = tostring(k)
	end
	M.last = { removed = #aom, industries = aom, kept = kept, at = os.time() }
	logs.say(string.format("%s: removed %d old AoM records from the vanilla greenify state (industries %s); kept %d",
		M.ID, #aom, table.concat(ids, " "), #kept))
	return true
end

-- Read only, for the remote probe (any Lua state, the game unchanged):
-- the real emissions state now. aom: the mod's records still there (0
-- after the clean-up), kept: the other records and why, last: what this
-- Lua state removed (nil in a state that did not run the update).
function M.inspect()
	local st, why = factors.readScriptState(factors.EMISSIONS_GS)
	if st == nil then return { state = why } end
	local levels = type(st.ecoLevels) == "table" and st.ecoLevels or nil
	local aom, kept = M.classify(levels)
	local records = 0
	for _ in pairs(levels or {}) do records = records + 1 end
	return {
		records = records, aom = aom, kept = kept, last = M.last,
		version = st.version, normalize = st.normalizeEmissionsOnProductivity,
		ecoLevels = levels ~= nil,
	}
end

return M
