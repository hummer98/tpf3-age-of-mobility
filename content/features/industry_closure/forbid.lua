-- After a closure bought, its industry type is kept from spawning again
-- for as long as vanilla keeps a type it closed itself (D-20261211-02 (2)).
-- Base build 40459 spawns industries from Lua (industries.script.tl): a
-- type it closes goes into its own game script's state,
-- IndustriesState.forbiddenTags = { { tag, untilTick }, ... } sorted by
-- untilTick, for 0.5 to 1 year (industry_spawn_util.tl 3-4 and 92-111,
-- forbidTagAfterClosure), and the spawn candidates leave out the tags
-- still forbidden (getForbiddenTags, read at every spawn). A closure of
-- AoM's is not one of vanilla's, so the tag is put in the same list the
-- same way, here: there is no event for it (the script's handleEvent
-- takes _debugExtendIndustry and setPauseIndustryClosure only), and the
-- GAME_SCRIPT component's state_native:insert writes another script's
-- real state (measured with emissions.gs).
--
-- The list is written whole (insert of the key), so an entry vanilla adds
-- in the same tick could be lost or could hide ours; the write is read
-- back on a later tick and made again when it is not there (M.TRIES).
--
-- Attraction does not look at this list (it asks vanilla's spot for one
-- type, makeIndustrySpawnProposal), so a type kept from spawning can
-- still be attracted (D-20261211-02 (2)).
--
-- What was done is kept in the feature's state, s.forbid (the last M.KEEP
-- closures), for reading from outside (docs/industry_closure_check.md).
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- vanilla's industries game script as the engine names it (the base
-- industry window reads it so, gui/entity_window/industry/industry.tl 59)
M.GS = "::/game_mechanics/industries/industries.gs"
-- vanilla's SpawnTimeoutAfterClosureMinYears / MaxYears
M.YEARS = { 0.5, 1.0 }
-- records kept in the state, and writes made before giving up
M.KEEP = 10
M.TRIES = 5

-- the timeout's random number in [0, 1) (the tests set their own)
M.random = function() return math.random() end

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- the timeout in years for a random number r, as vanilla draws it
-- (math_util.lerp(min, max, r))
function M.years(r)
	r = num(r) or 0
	return M.YEARS[1] + (M.YEARS[2] - M.YEARS[1]) * r
end

-- the timeout in ticks (updateCount steps) as vanilla counts it:
-- ceil(years x a default year in ms / (1000 x dt)); nil when it cannot be
-- told (a paused game's dt is 0)
function M.ticks(years, yearMs, dt)
	years, yearMs, dt = num(years), num(yearMs), num(dt)
	if not years or not yearMs or not dt or dt <= 0 or yearMs <= 0 then return nil end
	return math.ceil(years * yearMs / (1000 * dt))
end

-- A new list: list (vanilla's forbiddenTags, sorted by untilTick) with
-- tag's entry replaced by { tag, untilTick } at its place in the order,
-- as forbidTagAfterClosure inserts it. Entries that are not { string,
-- number } are left out.
function M.place(list, tag, untilTick)
	local out = {}
	for _, f in ipairs(type(list) == "table" and list or {}) do
		if type(f) == "table" and type(f.tag) == "string" and num(f.untilTick) and f.tag ~= tag then
			out[#out + 1] = { tag = f.tag, untilTick = num(f.untilTick) }
		end
	end
	local index = #out + 1
	while index > 1 and out[index - 1].untilTick > untilTick do
		index = index - 1
	end
	table.insert(out, index, { tag = tag, untilTick = untilTick })
	return out
end

-- does the list keep tag from spawning until untilTick at least
function M.holds(list, tag, untilTick)
	for _, f in ipairs(type(list) == "table" and list or {}) do
		if type(f) == "table" and f.tag == tag and (num(f.untilTick) or -1) >= untilTick then return true end
	end
	return false
end

-- the game's tick (GAME_TIME.updateCount, vanilla's currentTick); nil
-- when it cannot be read
function M.tick()
	local ok, world = pcall(api.engine.util.getWorld)
	if not ok then return nil end
	local gt = engine.getComp(world, api.type.ComponentType.GAME_TIME)
	return gt and num(gt.updateCount) or nil
end

-- vanilla's industries GAME_SCRIPT component, or nil and why
local function component()
	local ok, c = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.GS)
		if e == nil or e < 0 then return nil end
		return api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
	end)
	if not ok then return nil, tostring(c) end
	if c == nil then return nil, "no " .. M.GS end
	return c
end

-- vanilla's forbiddenTags now ({} when the state has none yet: its
-- update makes it so), or nil and why
function M.read()
	local c, why = component()
	if not c then return nil, why end
	local ok, list = pcall(function()
		local st = c.state
		if type(st) ~= "table" then return nil end
		return st.forbiddenTags or {}
	end)
	if not ok then return nil, tostring(list) end
	if type(list) ~= "table" then return nil, "no state in " .. M.GS end
	return list
end

-- writes tag until untilTick into vanilla's forbiddenTags; true, or
-- false and why
function M.write(tag, untilTick)
	local list, why = M.read()
	if not list then return false, why end
	local c, cwhy = component()
	if not c then return false, cwhy end
	local new = M.place(list, tag, untilTick)
	local ok, err = pcall(function() c.state_native:insert("forbiddenTags", new) end)
	if not ok then return false, tostring(err) end
	return true
end

-- A closure done at game time now (ms): the record of the tag to keep
-- from spawning, its timeout drawn now; written by M.step. Nothing for no
-- tag (vanilla skips an empty one too). Returns the record.
function M.add(s, tag, now)
	if type(tag) ~= "string" or tag == "" then return nil end
	local list = type(s.forbid) == "table" and s.forbid or {}
	local rec = { tag = tag, at = now, years = M.years(M.random()), status = "pending", tries = 0 }
	list[#list + 1] = rec
	while #list > M.KEEP do table.remove(list, 1) end
	s.forbid = list
	return rec
end

-- is a record still to be written or read back
function M.open(s)
	for _, r in ipairs(type(s.forbid) == "table" and s.forbid or {}) do
		if r.status == "pending" or r.status == "written" then return true end
	end
	return false
end

-- One look (from update, dt its step in seconds): pending records are
-- written once the tick and dt can be read; written ones are read back
-- on a later tick, made again when missing, given up after M.TRIES
-- writes. log(level, line). True when a record changed.
function M.step(s, dt, log)
	if not M.open(s) then return false end
	local tick = M.tick()
	if not tick then return false end
	local changed = false
	for _, r in ipairs(s.forbid) do
		if r.status == "pending" then
			local ok, yearMs = pcall(api.util.getDefaultYearDuration)
			local n = M.ticks(r.years, ok and yearMs or nil, dt)
			if n then
				r.tick, r.dt, r.untilTick = tick, dt, tick + n
				r.status, r.tries = "written", 0
				changed = true
			end
		end
		if r.status == "written" and (r.tries == 0 or tick > (num(r.wroteTick) or tick)) then
			local list = r.tries > 0 and M.read() or nil
			if list and M.holds(list, r.tag, r.untilTick) then
				r.status = "confirmed"
				log("info", string.format("closed %s kept from spawning until tick %d (%.2f years), read back from %s",
					r.tag, r.untilTick, r.years, M.GS))
			elseif r.tries >= M.TRIES then
				r.status = "failed"
				log("warn", string.format("closed %s: could not keep it from spawning (%d writes to %s not read back)", r.tag, r.tries, M.GS))
			else
				local ok, err = M.write(r.tag, r.untilTick)
				r.tries = r.tries + 1
				r.wroteTick = tick
				if not ok then r.err = err end
			end
			changed = true
		end
	end
	return changed
end

return M
