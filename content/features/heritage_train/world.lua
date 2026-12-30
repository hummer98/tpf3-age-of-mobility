-- The heritage train's reads of the game, each one guarded: what cannot be
-- read comes back as nil, nothing raises. Read only.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local company = require "hummer_age_of_mobility::/features/aom_window/company_world.lua"
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local money = require "hummer_age_of_mobility::/features/industry_closure/world.lua"

local M = {}

-- every railway vehicle's id, others' and those in depots too; nil when
-- they cannot be listed
M.trains = company.trains

local function finite(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function enum(kind, name)
	local ok, v = pcall(function() return api.type.enum[kind][name] end)
	return ok and v or nil
end

-- The entity's revision, its first two numbers; nil when unreadable. The
-- first changes with a sale, the second with every change of the vehicles,
-- neither by running (measured 2026-12-27, build 40464)
function M.revision(id)
	local ok, a, b = pcall(function()
		local num = api.engine.getRevision(id).num
		return num[1], num[2]
	end)
	if ok and finite(a) then return a, b end
	return nil
end

-- Light rail comes with the railway's vehicles (bought at the same depot):
-- one of the tram modes, read as express_fare's isLightrail does. Modes
-- that cannot be read are taken as a railway's there, and so here
local TRAM_MODES = { "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }
local function lightrail(tv)
	for _, name in ipairs(TRAM_MODES) do
		local mode = enum("TransportMode", name)
		local ok, v = pcall(function() return tv.config.transportModes[mode] end)
		if mode ~= nil and ok and (v == true or (tonumber(v) or 0) > 0) then return true end
	end
	return false
end

-- seats for passengers now (vehicle_util.isCurrentlyAbleToHoldPassengers);
-- nil when it cannot be told
local function passengers(tv)
	local ok, v = pcall(function()
		return tonumber(tv.config.capacities[api.res.cargoTypeRep.getPassengerCargoTypeId() + 1])
	end)
	if ok and v ~= nil then return v > 0 end
	return nil
end

-- the vehicles front to back, by model name: ids change with the mods in
-- use. Empty when one cannot be read
local function partsOf(tv)
	local ok, out = pcall(function()
		local parts, found = engine.vec(tv.transportVehicleConfig.vehicles), {}
		for i = 1, engine.maxn(parts) do
			local part = parts[i].part
			local model, bought = api.res.modelRep.getName(part.modelId), parts[i].purchaseTime
			if type(model) ~= "string" or model == "" or not finite(bought) then return {} end
			found[i] = { model = model, bought = bought, reversed = part.reversed == true }
		end
		return found
	end)
	return ok and out or {}
end

-- the shop's name for the multiple unit in front; nil for none
local function unitOf(tv)
	local ok, mu = pcall(function() return engine.vec(tv.transportVehicleConfig.muFileNames)[1] end)
	return ok and type(mu) == "string" and mu ~= "" and mu or nil
end

-- One train: { id, num (its revision's first number), own, lightrail,
-- passengers, line, depot, parts, mu }, { id, num, gone = true } for one sold;
-- nil when it cannot be read. A sold one reads as nil once time has gone on,
-- and entityExists says true. While the game is still paused reading it
-- raises ("Invalid entity") and entityExists says false (both measured
-- 2026-12-28, build 40464): that false tells it from a read that failed
function M.train(id)
	local CT = api.type.ComponentType
	local ok, tv = pcall(api.engine.getComponent, id, CT.TRANSPORT_VEHICLE)
	if not ok then
		local okE, exists = pcall(function() return api.engine.entityExists(id) end)
		if not (okE and exists == false) then return nil end
		tv = nil
	end
	local t = { id = id, num = M.revision(id) }
	if tv == nil then
		t.gone = true
		return t
	end
	local okOwn, own = pcall(function()
		local po = api.engine.getComponent(id, CT.PLAYER_OWNED)
		return po ~= nil and po.player == api.engine.util.getPlayer()
	end)
	if not okOwn then return nil end
	t.own = own
	t.lightrail = lightrail(tv)
	t.passengers = passengers(tv)
	t.parts = partsOf(tv)
	t.mu = unitOf(tv)
	local okLine, line, state = pcall(function() return tv.line, tv.state end)
	if not okLine then return nil end
	t.line = line
	t.depot = state ~= nil and state == enum("TransportVehicleState", "IN_DEPOT")
	return t
end

-- the station a stop is at: its number within the group counts from 0
-- (celebrations.script.tl 241, build 40464); the group's first one when
-- the number is not usable
local function stationOf(stop)
	local stations = engine.vec(api.engine.getComponent(stop.stationGroup, api.type.ComponentType.STATION_GROUP).stations)
	local ok, number = pcall(function() return stop.station end)
	return ok and finite(number) and stations[number + 1] or stations[1]
end

-- The line's name and the town of its first stop: { lineName, town,
-- townName }; nil when one of them cannot be read
function M.place(line)
	local ok, place = pcall(function()
		local stop = engine.vec(api.engine.getComponent(line, api.type.ComponentType.LINE).stops)[1]
		local town = api.engine.system.stationSystem.getTown(stationOf(stop))
		if not finite(town) or town < 0 then return nil end
		return { lineName = company.lineName(line), town = town, townName = api.engine.util.getEntityName(town) }
	end)
	if ok and place and place.lineName and type(place.townName) == "string" and place.townName ~= "" then return place end
	return nil
end

-- whether the game has a model of this name now
function M.known(model)
	local ok, id = pcall(function() return api.res.modelRep.find(model) end)
	return ok and finite(id) and id >= 0
end

-- What the shop asks for one vehicle of a model now. price_index has the
-- price index in this very number: it is not to be applied again
function M.price(model)
	local ok, price = pcall(function()
		local id = api.res.modelRep.find(model)
		if not finite(id) or id < 0 then return nil end
		return tonumber(api.res.modelRep.get(id).metadata.cost.price)
	end)
	-- (a price below 0 would make the whole train cheaper)
	return ok and finite(price) and price >= 0 and price or nil
end

-- a train's name { model, mu, name (the one kept with it) } in the player's
-- language, its picture in the shop, and the game's day { y, m, d } and as text
M.nameOf, M.pictureOf, M.date, M.dateText = company.nameOf, company.pictureOf, company.date, company.dateText

-- money as the game writes it
function M.moneyText(v, lang)
	local ok, s = pcall(function() return api.util.formatMoney(v) end)
	if ok and type(s) == "string" and s ~= "" then return s end
	return cost.money(v, lang)
end

-- whether the player can pay v. A balance that cannot be read does not
-- stand in the way, nor does a debt when it is free
function M.canPay(v)
	if v <= 0 then return true end
	local b = money.balance()
	return b == false or cost.enough(b, v)
end

-- the player pays v; whether it went
M.pay = money.book

-- Whether the town's reputation falls when it is taken down: the town
-- develops (towns.script.tl decreaseReputation does nothing else) and rates
-- it (celebrations.script.tl townCanImproveReputation reads it so). What
-- cannot be read is taken for a yes: a town told of in vain
function M.falls(town)
	local ok, t = pcall(function() return api.engine.getComponent(town, api.type.ComponentType.TOWN) end)
	if not ok then return true end
	if t == nil then return false end
	local okD, develops = pcall(function() return t.developmentActive end)
	if okD and develops == false then return false end
	local okS, sensitivity = pcall(function()
		local util = ug_require "::/game_mechanics/towns/town_util.tl"
		-- (one town's state; the other call copies every town's)
		local native, state = util.externalGetTownStateViaNative, nil
		if native then state = native(town) else state = util.externalGetTownState(town) end
		return util.getRatingSensitivity(state or {}, "urban_care")
	end)
	return not (okS and finite(sensitivity) and sensitivity <= 0)
end

-- The town's reputation to 0 %: one penalty of 1 does it whatever else
-- weighs on it (measured 2026-12-27, build 40464). With a reason of our own
-- the town window lists none for it
function M.takeReputation(town)
	return (pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "decreaseReputation", { townEntity = town, amount = -1, reason = "HeritageTrain" }))
	end))
end

-- whether the game is played with infinite money
function M.infiniteMoney() return money.balance() == nil end

-- the calendar's month, counted from year 0; nil when unreadable. It
-- follows the calendar speed, as the ten years are the calendar's
function M.month(now)
	local ok, month = pcall(function()
		local d = api.engine.util.getCalendarDate(math.floor(now))
		return tonumber(d.year) * 12 + tonumber(d.month) - 1
	end)
	return ok and finite(month) and month or nil
end

return M
