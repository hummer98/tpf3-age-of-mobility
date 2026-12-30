-- The engine reads of the company's records (company_look.lua, and
-- express_fare for the train a line is known by), each one guarded: a
-- field another build does not have reads as nil, nothing raises. Read
-- only. Never getVehicleInfo / getVehicleData: a train in a depot gives an
-- assert and a stack trace in the log each time.
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

local function try(fn, ...)
	local ok, v = pcall(fn, ...)
	if ok then return v end
	return nil
end

local function field(o, k)
	if o == nil then return nil end
	return try(function() return o[k] end)
end

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function str(v) return type(v) == "string" and v ~= "" and v or nil end

-- the ids of every railway vehicle, those in depots and not the player's
-- too; nil when they cannot be listed
function M.trains()
	local list = try(function() return api.engine.util.vehicle.getVehiclesByCarrier(api.type.enum.Carrier.RAIL) end)
	if list == nil then return nil end
	local out = {}
	local ids = engine.vec(list)
	for i = 1, engine.maxn(ids) do
		if finite(ids[i]) then out[#out + 1] = ids[i] end
	end
	return out
end

-- a .mdl's landVehicle; nil without one
local function landVehicle(id)
	return try(function() return api.res.modelRep.get(id).metadata.landVehicle end)
end

-- .mdl id -> { top (m/s) or false, engine }: a definition does not change
-- while the game runs. Per Lua state, only to skip work
local models = {}
local function modelOf(id)
	local m = models[id]
	if m == nil then
		local lv = landVehicle(id)
		local top = field(lv, "topSpeed")
		m = { top = finite(top) and top > 0 and top or false, engine = engine.maxn(engine.vec(field(lv, "engines"))) > 0 }
		models[id] = m
	end
	return m
end

-- the .mdl ids of a train's parts, in order; empty when one is unreadable
local function partsOf(tv)
	local parts, out = engine.vec(field(field(tv, "transportVehicleConfig"), "vehicles")), {}
	for i = 1, engine.maxn(parts) do
		local id = field(field(parts[i], "part"), "modelId")
		if not finite(id) or id < 0 then return {} end
		out[i] = id
	end
	return out
end

-- the train's top speed (m/s): the least of its parts', as the vehicle
-- shop has it (vehicle_store_util.tl); times the train's own scale where
-- that is over 1. nil when a part has none
local function topOf(tv, parts)
	local least = nil
	for _, id in ipairs(parts) do
		local top = modelOf(id).top
		if not top then return nil end
		if least == nil or top < least then least = top end
	end
	local scale = field(field(tv, "modifiers"), "topSpeedScale")
	return least and finite(scale) and scale > 1 and least * scale or least
end

-- What stands for a train: { model, mu, name }. A multiple unit as the shop
-- shows it (its own name, its first vehicle's picture); a train put
-- together by hand its locomotive (the first vehicle when that has an
-- engine, else the first that has one, else the first).
local function lookOf(tv, parts)
	if #parts == 0 then return {} end
	local mu = str(engine.vec(field(field(tv, "transportVehicleConfig"), "muFileNames"))[1])
	local at = 1
	if not mu then
		for i, id in ipairs(parts) do
			if modelOf(id).engine then
				at = i
				break
			end
		end
	end
	local out = { model = str(try(function() return api.res.modelRep.getName(parts[at]) end)), mu = mu }
	out.name = M.nameOf(out)
	return out
end

-- the id of a resource by its file name; nil when it is not there
local function find(rep, name)
	local id = name and try(function() return api.res[rep].find(name) end) or nil
	return finite(id) and id >= 0 and id or nil
end

-- a .mdl's description as the game has it now; nil when it is gone
local function description(file)
	local id = find("modelRep", file)
	return id and try(function() return api.res.modelRep.get(id).metadata.description end) or nil
end

-- the name of e = { model, mu, name } in the game's language now; the name
-- kept with it when its files are gone
function M.nameOf(e)
	local id = find("multipleUnitRep", e.mu)
	local name = id and str(try(function() return api.res.multipleUnitRep.get(id).name end)) or nil
	return name or str(field(description(e.model), "name")) or str(e.name)
end

-- its picture in the shop's window; nil without one
function M.pictureOf(e)
	return str(field(description(e.model), "icon3d"))
end

-- a line's name; nil for none (a train on no line)
function M.lineName(line)
	if not finite(line) or line < 0 or engine.getComp(line, api.type.ComponentType.LINE) == nil then return nil end
	return str(try(function() return api.engine.util.getEntityName(line) end))
end

-- a station group's name; nil without one
local function stationName(group)
	if not finite(group) or group < 0 or engine.getComp(group, api.type.ComponentType.STATION_GROUP) == nil then return nil end
	return str(try(function() return api.engine.util.getEntityName(group) end))
end

-- The names of the two stations a train on its way is between: the stop it
-- goes to (stopIndex, from 0: it moves on as the train leaves a stop) and
-- the one before it in the line. nil when that is not sure: the train must
-- have left the stop before last of all (lineStopDepartures: each stop's
-- last departure, 0 for none), else it is fresh out of a depot, passed over
-- a stop or was sent elsewhere.
local function endsOf(tv)
	local stops = engine.vec(field(engine.getComp(field(tv, "line"), api.type.ComponentType.LINE), "stops"))
	local left = engine.vec(field(tv, "lineStopDepartures"))
	local n, at = engine.maxn(stops), tonumber(field(tv, "stopIndex"))
	if n < 2 or engine.maxn(left) ~= n or not finite(at) or at < 0 or at >= n or at % 1 ~= 0 then return nil end
	local before = at > 0 and at or n
	local last = tonumber(left[before])
	if not finite(last) or last <= 0 then return nil end
	for i = 1, n do
		local t = tonumber(left[i])
		if i ~= before and not (finite(t) and t < last) then return nil end
	end
	local from, to = stationName(field(stops[before], "stationGroup")), stationName(field(stops[at + 1], "stationGroup"))
	if not from or not to then return nil end
	return from, to
end

-- One train: { own (the player's), running (on its way, not standing at a
-- station nor in a depot), top (m/s, nil unknown), look() (lookOf), line,
-- ends() (endsOf) }; nil when it is gone
function M.train(id)
	local CT = api.type.ComponentType
	local tv = engine.getComp(id, CT.TRANSPORT_VEHICLE)
	if tv == nil then return nil end
	local parts = partsOf(tv)
	local state, enRoute = field(tv, "state"), try(function() return api.type.enum.TransportVehicleState.EN_ROUTE end)
	return {
		own = field(engine.getComp(id, CT.PLAYER_OWNED), "player") == try(function() return api.engine.util.getPlayer() end),
		running = state ~= nil and state == enRoute,
		top = topOf(tv, parts),
		look = function() return lookOf(tv, parts) end,
		line = field(tv, "line"),
		ends = function() return endsOf(tv) end,
	}
end

-- the model that stands for the player's first train (a test view's
-- picture); nil without a train
function M.someModel()
	for _, id in ipairs(M.trains() or {}) do
		local t = M.train(id)
		local model = t and t.own and t.look().model or nil
		if model then return model end
	end
	return nil
end

-- how fast a train on its way goes (m/s): getSpeed, far cheaper than the
-- MOVE_PATH component; that one where a build has no getSpeed
function M.speed(id)
	local v = try(function() return api.engine.util.vehicle.getSpeed(id) end)
	if v == nil then v = field(field(engine.getComp(id, api.type.ComponentType.MOVE_PATH), "dyn"), "speed") end
	return finite(v) and v or nil
end

-- The train a line is known by: the make-up most of these vehicles have,
-- the first read of two as many. { model, mu, name }; empty without one.
function M.usual(vehicles)
	local count, list = {}, {}
	for _, id in ipairs(vehicles) do
		local tv = engine.getComp(id, api.type.ComponentType.TRANSPORT_VEHICLE)
		local parts = partsOf(tv)
		if #parts > 0 then
			local key = table.concat(parts, ",")
			if not count[key] then
				count[key] = 0
				list[#list + 1] = { key = key, tv = tv, parts = parts }
			end
			count[key] = count[key] + 1
		end
	end
	local best = nil
	for _, x in ipairs(list) do
		if not best or count[x.key] > count[best.key] then best = x end
	end
	return best and lookOf(best.tv, best.parts) or {}
end

-- the game's day as { y, m, d }; an empty table when it cannot be read
function M.date()
	local now = engine.gameTime()
	local d = now and try(function() return api.engine.util.getCalendarDate(now) end) or nil
	return { y = tonumber(field(d, "year")), m = tonumber(field(d, "month")), d = tonumber(field(d, "day")) }
end

-- an entry's day as the game writes a long date; nil without one
function M.dateText(e)
	if not (e.y and e.m and e.d) then return e.y and tostring(e.y) or nil end
	local F = field(api.type.enum, "DateFormat")
	return str(try(function() return api.util.formatDate(api.type.Date.new(e.y, e.m, e.d), F.LONG) end))
		or string.format("%d-%02d-%02d", e.y, e.m, e.d)
end

-- the month's number, as express_fare counts them; nil when unreadable
function M.month(now)
	local y = try(function() return api.util.getDefaultYearDuration() end)
	return now and finite(y) and y > 0 and math.floor(now / (y / 12)) or nil
end

-- a default game day in ms; nil when it cannot be read
function M.dayMs()
	local y = try(function() return api.util.getDefaultYearDuration() end)
	return finite(y) and y > 0 and y / 365.25 or nil
end

function M._resetForTests() models = {} end

return M
