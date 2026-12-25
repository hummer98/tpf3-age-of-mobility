-- Keeps the town pollution rating on the formula build 40459 brought
-- (D-20261211-08): the rating divides a town's pollution by
-- max(area, 5 km²) when the real emissions state has
-- normalizeEmissionsOnProductivity = true, and by min(area, 10 km²)
-- otherwise, also when the state is nil (town_util.tl getRatingPollution,
-- 355-359, build 40459; it reads the GAME_SCRIPT component's state,
-- emission_util.externalGetEmissionState).
--
-- Why the mod writes it (build 40459, emission_legacy_util.tl 8-48,
-- emissions.script.tl 35-41 and 301-308):
--   - on load the engine sends handleLegacy; a state whose version is not 3
--     (nil in a game started on 40459: only MakeGreen ever sets it) goes
--     through updateLegacyState, which sets normalize to false for any
--     version below 3 (nil counts as -1) and the version to 3. So even
--     vanilla goes back to the old formula once saved and loaded;
--   - the vanilla update would set a missing normalize to true, but with
--     the factors on it gets the mod's view (wrap.lua) and its set() is
--     dropped, so a new game keeps normalize nil (old formula) until this
--     step; with them off it sets it, but not the version (see above).
-- Written: normalizeEmissionsOnProductivity = true, and version = 3 when
-- it is nil or below 3, so the next load's handleLegacy finds version 3
-- and leaves the state alone (up to build 40460; 40461, below). ecoLevels is never touched. A version
-- below 2 (or nil) with eco levels in it keeps its version: those levels
-- may still be the pre-version-2 integers that only updateLegacyState
-- converts (emission_legacy_util.tl 19-39). A version above 3 (a later
-- build) is left as it is, but normalize is still set to true.
-- Build 40461 raised currentVersion to 4 (emission_legacy_util.tl 6), and
-- its handleLegacy writes ecoLevel[3] = 0.2 into every record of a state
-- below 4 (46-50). This stays at 3 all the same (as factors.STATE_VERSION):
-- writing 4 before handleLegacy runs on a save made on 40460 would leave
-- that save's vanilla greenify records without the [3] that 40461's
-- update reads. 40461's update does not read the version; a 40461 state
-- (4, normalize true) is left alone here.
--
-- When: from the wrapped update (wrap.lua M.update), with the factors
-- (emission_factors) on or off (D-20261211-08 addendum 1: the rating
-- formula is not tied to that switch, and the rating's texts show either
-- way; the wrap is the feature's alwaysModifiers), on every call, paused
-- (dt 0) too, so a state handleLegacy set back is put right on the first
-- update after the load, whichever of the two the engine runs first. Each
-- call reads the state (vanilla's own 40459 update reads it every tick
-- too, emissions.script.tl 35); it writes only when the state is off.
-- Not in a call where cleanup.lua wrote: one state:set() per call, so a
-- read cannot return the state from before the other write.
--
-- What it wrote goes into the state itself, under aomNormalize (the
-- probe reads it from any Lua state; this module's M.last is only in the
-- Lua state that ran the update).
local logs = require "hummer_age_of_mobility::/core/log.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"

local M = {}

M.ID = "emission_factors"

-- the version that handleLegacy leaves alone (emission_legacy_util
-- currentVersion, build 40459)
M.VERSION = 3
-- below this the legacy update converts eco levels (version < 2)
M.CONVERTED_FROM = 2
-- the key of the mod's note in the real state
M.MARK = "aomNormalize"

-- writes in a row that are read back still off before a pause (a write
-- that does not stick would otherwise come back every tick), and the
-- pause after it or after a failed read or write (seconds, os.time)
M.MAX_WRITES = 3
M.RETRY_S = 60

-- What this Lua state wrote last: { at, gameTime, fromVersion,
-- fromNormalize, version, writes }, nil while it wrote nothing.
M.last = nil

local function isEmpty(t)
	return type(t) ~= "table" or next(t) == nil
end

-- What to write into the state st (as state:get() gives it): nil and why
-- not, or { version = 3 or nil, normalize = true }.
function M.plan(st)
	if st ~= nil and type(st) ~= "table" then return nil, "not a table" end
	st = st or {}
	local v = st.version
	local needVersion = false
	if v == nil then
		needVersion = true
	elseif type(v) == "number" and v < M.VERSION then
		needVersion = true
	end
	if needVersion and (v == nil or v < M.CONVERTED_FROM) and not isEmpty(st.ecoLevels) then
		needVersion = false
	end
	local needNormalize = st.normalizeEmissionsOnProductivity ~= true
	if not needVersion and not needNormalize then return nil, "on" end
	return { version = needVersion and M.VERSION or nil, normalize = true }
end

local function gameTime()
	local ok, t = pcall(function()
		return api.engine.getComponent(api.engine.util.getWorld(), api.type.ComponentType.GAME_TIME).gameTime
	end)
	return ok and tonumber(t) or nil
end

local function warnOnce(c, key, msg)
	c.warned = c.warned or {}
	if c.warned[key] then return end
	c.warned[key] = true
	logs.say(M.ID .. ": WARNING " .. msg)
end

-- One step for a Lua state; c: that state's cache table (wrap's). Returns
-- true when it wrote.
function M.step(state, c)
	local now = os.time()
	if c.pausedUntil and now < c.pausedUntil then return false end
	c.pausedUntil = nil
	local ok, st = pcall(function() return state:get() end)
	if not ok then
		c.pausedUntil = now + M.RETRY_S
		warnOnce(c, "get", "cannot read the emissions state to keep the town pollution rating formula: " .. tostring(st))
		return false
	end
	local p, why = M.plan(st)
	if not p then
		c.writes = 0
		if why ~= "on" then warnOnce(c, "shape", "the emissions state is " .. why .. ": left as it is") end
		return false
	end
	c.writes = (c.writes or 0) + 1
	if c.writes > M.MAX_WRITES then
		c.writes = 0
		c.pausedUntil = now + M.RETRY_S
		warnOnce(c, "stick", "the emissions state is still off the 40459 rating formula (normalizeEmissionsOnProductivity " ..
			tostring(st and st.normalizeEmissionsOnProductivity) .. ", version " .. tostring(st and st.version) .. ") after " ..
			M.MAX_WRITES .. " writes: tried again every " .. M.RETRY_S .. " s")
		return false
	end
	local out = st or {}
	local fromVersion, fromNormalize = tostring(out.version), tostring(out.normalizeEmissionsOnProductivity)
	out.normalizeEmissionsOnProductivity = true
	if p.version then out.version = p.version end
	local mark = {
		at = now, gameTime = gameTime(), fromVersion = fromVersion, fromNormalize = fromNormalize,
		version = out.version,
	}
	local prev = type(out[M.MARK]) == "table" and tonumber(out[M.MARK].writes) or 0
	mark.writes = prev + 1
	out[M.MARK] = mark
	local okSet, err = pcall(function() state:set(out) end)
	if not okSet then
		c.writes = 0
		c.pausedUntil = now + M.RETRY_S
		warnOnce(c, "set", "cannot write the emissions state to keep the town pollution rating formula: " .. tostring(err))
		return false
	end
	M.last = mark
	logs.say(string.format("%s: town pollution rating on the 40459 formula: normalizeEmissionsOnProductivity %s -> true, version %s -> %s",
		M.ID, fromNormalize, fromVersion, tostring(out.version)))
	return true
end

-- Read only, for the probe (any Lua state, the game unchanged): the real
-- state's version and normalize, whether the rating uses the 40459
-- formula (on), what the mod wrote last (mark: { at (os.time), gameTime
-- (ms), fromVersion, fromNormalize, version, writes (count over the
-- save's life) }, nil while it never wrote) and last (this Lua state's).
function M.inspect()
	local st, why = factors.readScriptState(factors.EMISSIONS_GS)
	if st == nil then return { state = why, on = false, last = M.last } end
	return {
		on = st.normalizeEmissionsOnProductivity == true,
		version = st.version, normalize = st.normalizeEmissionsOnProductivity,
		mark = st[M.MARK], last = M.last,
	}
end

return M
