-- The big events' reads of the game and the commands they send, each one
-- guarded: what cannot be read comes back as nil, nothing raises.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local heritage = require "hummer_age_of_mobility::/features/heritage_train/world.lua"
local logic = require "hummer_age_of_mobility::/features/expo/logic.lua"
local site = require "hummer_age_of_mobility::/features/expo/site/site.lua"

local M = {}

local finite = logic.finite

local function CT(name) return api.type.ComponentType[name] end

local function try(f, ...)
	local ok, v = pcall(f, ...)
	if ok then return v end
	return nil
end

-- the calendar's month (logic.lua), and whether the town's reputation falls
-- when it is taken down
M.month, M.falls = heritage.month, heritage.falls
-- the calendar's day { y, m, d }, and one as the game writes it
M.date, M.dateText = heritage.date, heritage.dateText

-- A whole number from 1 to n. The game's own generator may begin alike in
-- every new game (not known), so the clock goes in too
function M.draw(n) return (math.random(0, 2 ^ 30) + os.time()) % n + 1 end

------------------------------------------------------------------------
-- towns
------------------------------------------------------------------------

-- vanilla's saved state of a game script, as the engine keeps it, or as a
-- table where it does not hand that out; path: the keys down to what is
-- wanted (a town's state alone is copied, not every town's)
local function saved(script, path)
	return try(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(script)
		local c = api.engine.getComponent(e, CT("GAME_SCRIPT"))
		local native = try(function() return c.state_native end)
		if native ~= nil then
			local found = native:findPath(path)
			return found ~= nil and found:asTable() or nil
		end
		local v = c.state
		for _, key in ipairs(path) do v = v[key] end
		return v
	end)
end

local GROWTH = "::/game_mechanics/towns/town_cargo.gs"

-- the town's experience; nil without a record of its growth: vanilla raises
-- when it is sent experience for such a town
function M.experience(town)
	local rec = saved(GROWTH, { "townState", town })
	local v = type(rec) == "table" and tonumber(rec.experience) or nil
	return finite(v) and v or nil
end

-- The level that goes with an experience. By the experience: the level in
-- the town's record follows a day later
function M.level(experience)
	return experience and try(function()
		return (ug_require "::/game_mechanics/towns/town_cargo_util.tl".getLevelAndFraction(experience))
	end)
end

-- what the town window calls a level, in the reader's language. Several of
-- the highest have the same name
function M.levelName(level)
	return level and try(function() return ug_require "::/game_mechanics/towns/town_util.tl".level2name(level) end)
end

-- Every town: { id, residents, develops, recorded }; nil when they cannot
-- be listed or one's residents cannot be read: the ranks would be wrong
function M.towns()
	return try(function()
		local sizes, out = api.engine.system.townBuildingSystem.getTown2personCapacitiesMap(), {}
		for _, town in ipairs(engine.entitiesWith(CT("TOWN"))) do
			-- { residential, commercial, industrial }; the first is what the
			-- town window calls its residents
			local n = tonumber(engine.vec(sizes[town])[1])
			if not n then error("no size") end
			out[#out + 1] = {
				id = town, residents = n, recorded = M.experience(town) ~= nil,
				develops = api.engine.getComponent(town, CT("TOWN")).developmentActive == true,
			}
		end
		return out
	end)
end

function M.isTown(town)
	return finite(town) and engine.exists(town) and engine.getComp(town, CT("TOWN")) ~= nil
end

M.nameOf = engine.nameOf

-- raw experience, with none of the bonuses; whether it was sent
function M.addExperience(town, amount)
	if not M.experience(town) then return false end
	return (pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "_debugAddExperience", { entity = town, amount = amount }))
	end))
end

-- the town's reputation, 0 to 1; nil when unreadable
function M.reputation(town)
	local score = try(function()
		local util = ug_require "::/game_mechanics/towns/town_util.tl"
		-- (one town's state; the other call copies every town's)
		local state
		if util.externalGetTownStateViaNative then state = util.externalGetTownStateViaNative(town) else state = util.externalGetTownState(town) end
		return tonumber(state.eventFactors.score)
	end)
	return finite(score) and score or nil
end

-- takes amount (above 0) off it; whether it was sent
function M.takeReputation(k, town, amount)
	return (pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "decreaseReputation", { townEntity = town, amount = -amount, reason = k.penalty }))
	end))
end

------------------------------------------------------------------------
-- where things are
------------------------------------------------------------------------

-- The town a building at this place counts for. By the place, before and
-- after it is built: the engine's other call wants a building that stands,
-- and whether the two agree at a border is not known
function M.closestTown(transf)
	local town = try(function()
		-- (not transf[13]: that read 0 in the game, 2026-11-04)
		local p = transf:getTransl()
		return api.engine.util.town.getClosestTown(api.type.Vec3f.new(p.x, p.y, p.z))
	end)
	return finite(town) and town >= 0 and town or nil
end

------------------------------------------------------------------------
-- the hall
------------------------------------------------------------------------

local function construction(entity) return api.engine.getComponent(entity, CT("CONSTRUCTION")) end

local function fileOf(con) return con.fileName end

-- Every hall of the kind on the map, the lowest id first; nil when they
-- cannot be listed, or a building among them cannot be read: it may be one
function M.halls(k)
	local out, unread = {}, false
	local ok = pcall(function()
		api.engine.system.streetConnectorSystem.forEachConstructionWithMetadata(site.METADATA, false, true, function(entity, con)
			-- called by the engine: an error must not leave it
			local file = try(fileOf, con)
			if file == nil then unread = true elseif file == k.con then out[#out + 1] = entity end
		end)
	end)
	if not ok or unread then return nil end
	table.sort(out)
	return out
end

-- What entity is now: "there" (a hall of the kind), "gone", nil when it
-- cannot be told (heritage_train/display/recovery.lua look has why so)
function M.look(k, entity)
	if not finite(entity) then return nil end
	local ok, con = pcall(construction, entity)
	if not ok then
		local okE, exists = pcall(function() return api.engine.entityExists(entity) end)
		return okE and exists == false and "gone" or nil
	end
	if con == nil then return "gone" end
	local file = try(function() return con.fileName end)
	if file == nil then return nil end
	return file == k.con and "there" or "gone"
end

-- how the hall lets people in as it stands (site.lua key); "gone", nil as
-- look
function M.built(k, entity)
	local at = M.look(k, entity)
	if at ~= "there" then return at end
	local params = try(function() return construction(entity).params end)
	return params ~= nil and site.key(site.state(params)) or nil
end

-- the building's part that people and goods go to
function M.sub(entity)
	return try(function() return engine.vec(construction(entity).subconstructions)[1] end)
end

-- A hall as it stands: { con, level, complete, open, after, cars (as built),
-- town }; level nil when it cannot be read
function M.hall(k, entity)
	local con = try(construction, entity)
	if con == nil then return nil end
	local level = try(function() return tonumber(con.persistentMetadata[site.METADATA].level) end)
	local s = site.state(try(function() return con.params end))
	return { con = entity, level = level, complete = level ~= nil and level >= k.looks.levels, open = s.open, after = s.after, cars = s.cars,
		town = M.closestTown(try(function() return con.transf end)) }
end

-- The hall that counts for the town: a complete one near it before another,
-- then the first. false: there is none; nil: that could not be told, which
-- one that cannot be read is enough for
function M.hallOf(k, town)
	local halls = M.halls(k)
	if halls == nil then return nil end
	local found = false
	for _, entity in ipairs(halls) do
		local h = M.hall(k, entity)
		if not h or h.town == nil or h.town == town and h.level == nil then return nil end
		if h.town == town and (not found or h.complete and not found.complete) then found = h end
	end
	return found
end

-- The hall of the record, as hallOf. From the opening on it is the one that
-- was opened, whatever town is nearest to it by now; looked for by the town
-- only when that one is gone
function M.hallFor(k, rec)
	if rec.con and rec.phase ~= "prep" then
		local at = M.look(k, rec.con)
		if at == nil then return nil end
		if at == "there" then return M.hall(k, rec.con) end
	end
	return M.hallOf(k, rec.town)
end

-- The places the engine has given it, for the readout: not what was asked
-- for but what is
function M.placesNow(entity)
	return try(function()
		local pc = api.engine.getComponent(M.sub(entity), CT("PERSON_CAPACITY"))
		return { capacity = tonumber(pc.capacity), weight = tonumber(try(function() return pc.pathfindingPreference.destinationWeight end)) }
	end)
end

-- What a hall is built of in this game, { { cargo, amount } }, 0 among
-- them: the difficulty's factor, or the one given, cut down to a whole number
-- as vanilla's script does (landmarks.script.tl). Raises when it cannot be read
local function needs(k, factor)
	factor = factor or api.res.getBaseConfig().advancedOptions.landmarkResources
	local out = {}
	for i, m in ipairs(k.tuning.materials) do out[i] = { cargo = m.cargo, amount = math.floor(m.amount * factor) } end
	return out
end

-- whether a hall is built without any materials in this game; false when
-- that cannot be read
function M.free(k)
	return try(function()
		for _, m in ipairs(needs(k)) do
			if m.amount > 0 then return false end
		end
		return true
	end) == true
end

local function word(v) return type(v) == "string" and v ~= "" and v or nil end

-- The materials to be brought, for the offer: { { cargo, amount, name, icon
-- } }, the last two as the game has them. One that is not needed is not
-- among them, nor one of which neither can be read. factor: as needs
function M.materials(k, factor)
	local out = {}
	for _, m in ipairs(try(needs, k, factor) or {}) do
		local info = engine.cargoInfo(m.cargo) or {}
		m.name, m.icon = word(info.name), word(info.icon)
		if m.amount > 0 and (m.name or m.icon) then out[#out + 1] = m end
	end
	return out
end

-- What of the materials is used up: { share (0 to 1), used, needed }, as
-- vanilla's script reckons it (landmarks.script.tl); nil when unreadable
function M.progress(k, entity)
	return try(function()
		local sub = M.sub(entity)
		local counts = saved("::/landmarks/landmarks.gs", { "entity2cargoType2count", sub }) or {}
		local used, needed = 0, 0
		for _, m in ipairs(needs(k)) do
			local n = m.amount
			used = used + math.min(tonumber(counts[api.res.cargoTypeRep.find(m.cargo)]) or 0, n)
			needed = needed + n
		end
		return { used = used, needed = needed, share = needed > 0 and used / needed or 1 }
	end)
end

-- Builds the hall anew in its place, at the level and letting in who it
-- should (site.lua params), the way vanilla does for a stage: the same
-- building to the engine, whose id and stops stay. Whether it was sent;
-- what became of it is seen at the next look
function M.rebuild(entity, level, wants)
	return pcall(function()
		local con = construction(entity)
		local ce = api.type.SimpleProposal.ConstructionEntity.new()
		ce.fileName, ce.transf = con.fileName, con.transf
		ce.params = site.params(try(function() return con.params.seed end), level, wants)
		ce.playerEntity = api.engine.util.getPlayer()
		local name = try(api.engine.util.getEntityName, entity)
		if name then ce.name = name end
		local p = api.type.SimpleProposal.new()
		p.constructionsToAdd = { ce }
		p.constructionsToRemove = { entity }
		p.old2new = { [entity] = 0 }
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(p, nil, true, false))
	end)
end

------------------------------------------------------------------------
-- visitors
------------------------------------------------------------------------

-- the ways of travel by their number
local function modeNames()
	local out = {}
	for _, name in ipairs({ "WALK", "DRIVE", "LINES" }) do
		local v = try(function() return api.type.enum.MoveMode[name] end)
		if v ~= nil then out[v] = name end
	end
	return out
end

-- where the i-th of the people is, and the person. One guarded call each:
-- there can be many at once, most of them elsewhere
local function whereIs(people, i, kind)
	local p = api.engine.getComponent(people[i], kind)
	return p.targetOrAtEntity, p
end

-- How many of the people who have just arrived are at each building of
-- subs: { [sub] = { [mode] = n } }, and how many people there were
function M.arrivals(param, subs)
	local out, names = {}, nil
	local people = try(function() return param.entities end)
	local n, kind = people ~= nil and try(function() return #people end) or 0, CT("SIM_PERSON")
	for i = 1, n do
		local ok, at, p = pcall(whereIs, people, i, kind)
		if ok and at ~= nil and subs[at] then
			names = names or modeNames()
			local mode = names[try(function() return p.lastMoveMode end)] or "?"
			out[at] = out[at] or {}
			out[at][mode] = (out[at][mode] or 0) + 1
		end
	end
	return out, n
end

-- Whether a stop or station for passengers is within the kind's stopRadius
-- of the hall's entrance; nil when that cannot be told. By the station's
-- box, so that the near end of a long platform counts. Goes through every
-- station of the map: for a window that is open, not for every frame
function M.stopNear(k, entity)
	return try(function()
		local t, e = construction(entity).transf, k.looks.entrance
		-- (the engine counts the columns from 0: x and y axis)
		local o, ax, ay = t:getTransl(), t:cols(0), t:cols(1)
		local x, y = o.x + ax.x * e[1] + ay.x * e[2], o.y + ax.y * e[1] + ay.y * e[2]
		local radius = k.tuning.stopRadius
		for _, station in ipairs(engine.entitiesWith(CT("STATION"))) do
			local near = try(function()
				local box = api.engine.getComponent(station, CT("BOUNDING_VOLUME")).bbox
				local dx = math.max(box.min.x - x, 0, x - box.max.x)
				local dy = math.max(box.min.y - y, 0, y - box.max.y)
				return dx * dx + dy * dy <= radius * radius
			end)
			if near then
				local terminals = engine.vec(api.engine.getComponent(station, CT("STATION")).terminals)
				for i = 1, engine.maxn(terminals) do
					if terminals[i].passengersUnload == true then return true end
				end
			end
		end
		return false
	end)
end

return M
