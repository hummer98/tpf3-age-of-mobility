-- The catalogue prices of price_index: what vehicles cost to buy
-- (D-20261116-54) and to run (D-20261124-05) follows the price index,
-- written into the resources the engine prices from. The shop, the
-- payment, the residual value and the sale price then agree; no
-- maintenance-contract bill for a difference.
-- Tracks, roads, bridges, tunnels and level crossings (D-20261116-55) are
-- not written here: their cost is read-only at run time ("cannot write to
-- read only member 'cost'", every one of 90 street and track templates, 9
-- bridges, 6 tunnels and 10 crossings, in game 2026-11-16), so their
-- builds are billed the difference after the build instead
-- (price_index.lua, 5.).
--
-- What the price probe showed in game (2026-11-16, price_probe_1):
-- - modelRep.get(id).metadata.cost written from a game script changes the
--   resource of the process: every worker and the GUI see the new value,
--   and a purchase through the GUI paid it (96882 -> 193764, spent 193764;
--   the shop, getDepreciatedValue and the sale price followed).
-- - Each load reads the resources again: the price is nominal right after
--   a load (with vanilla's difficulty scales already in: post_run_util
--   applyCostScale runs at postRunFn).
-- - Every worker has its own Lua state, so a nominal remembered in one is
--   not seen by the others, and a worker that took a written price for the
--   nominal would scale it twice.
-- Hence what a load's resources carry is kept in the feature's state, per
-- kind, as { stamp = the load's id (core/load_marker.lua), factor = the
-- index last written }: a stamp other than this load's means the resources
-- are as loaded (nominal); this load's stamp means they are nominal x
-- factor, and the nominal is the value read divided by it. Writes are
-- absolute (nominal x index), never "x the change", so writing again with
-- the same index changes nothing. No per-resource table in the state: the
-- state is copied on every get, and there are hundreds of models.
--
-- The kinds and their fields (vehicle: the one vanilla's applyCostScale
-- scales with the difficulty, post_run_util.tl):
-- - vehicle: modelRep, models with metadata.transportVehicle,
--   metadata.cost. price -1 leaves the price to the engine, which
--   multiplies priceScale in (model_metadata_util.addCostMetadata fills
--   price from the running cost x 6 x priceScale at load, so a -1 left at
--   run time is a model that step skipped); vanilla multiplies priceScale
--   then and price otherwise, and so does this. A price of 0 (free) or
--   another negative value is left alone.
-- - running: modelRep, the same models, metadata.maintenance.runningCosts
--   (D-20261124-05: what a vehicle costs to run a year follows the index
--   like what it costs to buy, so the shop, the vehicle window and the
--   payment agree; bill.lua no longer surcharges the running cost row).
--   Written in game 2026-11-24 (16,147 -> 32,294): the GUI saw it,
--   getRunningCost gave it and the month's bill doubled; a load reads the
--   nominal again. Vanilla fills runningCosts at load (addCostMetadata,
--   round(...) when it is -1) and ship_rework sets it there too (a
--   loadModel modifier), so what this reads at run time as the nominal is
--   theirs, and the index goes on it once. 0 (free) and a negative value
--   (-1 left by a model that step skipped) are left alone.
-- - running_pass: the running costs of the railway's passenger cars
--   (D-20261201-13: a rail vehicle with seats, light rail not), written
--   as nominal x (0.4 x price index + 0.6 x wage index): the players' fare
--   income on passenger trains outgrew their costs, and on a real railway
--   most of what a passenger car costs to run is wages. A kind of its own,
--   not running with another factor: the state keeps one factor per kind,
--   and the nominal is read back as the value / that factor, so two
--   factors under one kind would read one of them back wrong at the next
--   year. Locomotives, wagons, trams, light rail, buses, ships and planes
--   stay in running: freight trains cost what they did, as decided.
--   Told apart at run time from modelRep, as vanilla's vehicle store and
--   its availability script read the same fields (carrier, transportModes,
--   compartments / loadConfigs / cargoEntry): a loadModel modifier runs in
--   another Lua state than the game script and could hand nothing over but
--   the model itself, and what other mods' modifiers made of the seats is
--   in the model at run time already.
-- Station modules (moduleRep) are not among them: stations are buildings,
-- priced by the year table (price_index.lua, 2.).
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- The share of a rail passenger car's running costs that follows the wage
-- index instead of the price index (D-20261201-13; provisional, to be set
-- again from test play). The one place it is set.
M.RAIL_PASS_WAGE_SHARE = 0.6

-- The share as a whole percent (60), for the texts that name it (the AoM
-- window's row, the feature's description): they take it from here, so a
-- change of the share above changes them too.
function M.wageSharePercent()
	return math.floor(M.RAIL_PASS_WAGE_SHARE * 100 + 0.5)
end

-- The factor the running costs of a rail passenger car carry at the price
-- index P and the wage index W: (1 - share) x P + share x W. W missing:
-- P (as every other kind).
function M.railPassFactor(P, W)
	P = tonumber(P) or 1
	W = tonumber(W) or P
	local share = M.RAIL_PASS_WAGE_SHARE
	return (1 - share) * P + share * W
end

local function round(v) return math.floor(v + 0.5) end

local function factorOf(applied)
	applied = tonumber(applied) or 1
	if applied <= 0 then applied = 1 end
	return applied
end

-- A vehicle model's cost as loaded, from the cost read now ({ price,
-- priceScale }) and the factor the resources carry (1: as loaded).
-- { field = "price" | "priceScale", value } or nil for a cost this does
-- not touch.
function M.nominalOf(cost, applied)
	if cost == nil then return nil end
	applied = factorOf(applied)
	local p = tonumber(cost.price)
	if p == nil then return nil end
	if p > 0 then
		-- the written price is round(nominal x factor); with factor >= 1
		-- dividing and rounding gives the integer nominal back exactly
		return { field = "price", value = applied == 1 and p or round(p / applied) }
	end
	if p == -1 then
		return { field = "priceScale", value = (tonumber(cost.priceScale) or 1) / applied }
	end
	return nil
end

-- A vehicle model's running costs as loaded ({ field = "runningCosts",
-- value } or nil for one this does not touch), from runningCosts read now
-- and the factor the resources carry. The same arithmetic as the price.
function M.runningNominalOf(maint, applied)
	if maint == nil then return nil end
	applied = factorOf(applied)
	local r = tonumber(maint.runningCosts)
	if r == nil or r <= 0 then return nil end
	return { field = "runningCosts", value = applied == 1 and r or round(r / applied) }
end

local function field(o, k)
	if o == nil then return nil end
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

local function enumValue(group, name)
	local ok, v = pcall(function() return api.type.enum[group][name] end)
	return ok and v or nil
end

-- what tells a railway from a light rail vehicle (vanilla's vehicle store,
-- partsCompatibleWithLightrail: a RAIL model with any tram mode is light
-- rail, bought at a railway depot; express_fare leaves it out alike)
local TRAIN_MODES = { "TRAIN", "ELECTRIC_TRAIN" }
local TRAM_MODES = { "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }

local function hasMode(modes, names)
	for _, n in ipairs(names) do
		local e = enumValue("TransportMode", n)
		if e ~= nil then
			for _, m in ipairs(modes) do if m == e then return true end end
		end
	end
	return false
end

local function passengerCargoId()
	local ok, id = pcall(function() return api.res.cargoTypeRep.getPassengerCargoTypeId() end)
	return ok and tonumber(id) or nil
end

-- whether a cargo type set takes passengers. As vanilla's vehicle store
-- tells it (vehicle_store_util getVehicleCargoCapacities): the set's
-- cargo types walked by cargoTypeRep.forEachCargoType (exclusions and
-- classes resolved by the engine) against the passenger cargo id. Where
-- that cannot be called, by name: the class (vanilla's models) or the
-- type (many other mods' .mdl files; ship_rework/cargo.lua), or the id
-- should the engine hand ids out.
local function takesPassengers(set, paxId)
	if set == nil then return false end
	if paxId ~= nil then
		local found = false
		local ok = pcall(function()
			api.res.cargoTypeRep.forEachCargoType(set, function(id)
				if tonumber(id) == paxId then found = true end
			end)
		end)
		if ok then return found end
	end
	for _, c in ipairs(engine.vec(field(set, "cargoClassesIncluded"))) do
		if c == "PASSENGERS" then return true end
	end
	for _, t in ipairs(engine.vec(field(set, "cargoTypesIncluded"))) do
		if t == "PASSENGERS" or (paxId ~= nil and type(t) == "number" and t == paxId) then return true end
	end
	return false
end

-- Whether a model's metadata.transportVehicle is a rail passenger car
-- (D-20261201-13): carrier RAIL, a train mode and no tram mode (light
-- rail is not one), and a load config with seats (capacity > 0 for
-- passengers; one that takes cargo as well counts). true, or false and
-- why ("not rail", "modes unread", "light rail", "no seats"). Anything
-- unreadable answers false: the model then costs what it did, never more.
function M.railPassenger(tv)
	if tv == nil then return false, "not rail" end
	local rail = enumValue("Carrier", "RAIL")
	local carrier = field(tv, "carrier")
	if rail == nil or carrier == nil or carrier ~= rail then return false, "not rail" end
	local modes = engine.vec(field(tv, "transportModes"))
	local tram = hasMode(modes, TRAM_MODES)
	-- a RAIL model has one of them: none read is a list not read
	if not tram and not hasMode(modes, TRAIN_MODES) then return false, "modes unread" end
	if tram then return false, "light rail" end
	local paxId = passengerCargoId()
	for _, comp in ipairs(engine.vec(field(tv, "compartments"))) do
		for _, lc in ipairs(engine.vec(field(comp, "loadConfigs"))) do
			local e = field(lc, "cargoEntry")
			if (tonumber(field(e, "capacity")) or 0) > 0 and takesPassengers(field(e, "cargoTypeSet"), paxId) then
				return true
			end
		end
	end
	return false, "no seats"
end

-- the running costs' holder of the vehicles that are (pass true) or are
-- not (false) rail passenger cars. isPass: the model's railPassenger
-- answer where the caller has it already (nil: asked here)
local function runningHolder(pass)
	return function(obj, isPass)
		local md = obj.metadata
		if md == nil or md.transportVehicle == nil then return nil end
		if isPass == nil then isPass = M.railPassenger(md.transportVehicle) == true end
		if isPass ~= pass then return nil end
		return md.maintenance
	end
end

local function priceIndexOnly(P) return P end

-- The kinds in log order. rep: the api.res repository (one for all: scan
-- lists the kinds together); holder(obj, isPass): the object carrying the
-- fields (nil: not this kind's); read(holder): the
-- fields nominalOf needs, copied out of the engine object; integer: the
-- fields the engine keeps as integers; factor(P, W): what the kind is
-- written with at the price index P and the wage index W; mayBeEmpty: no
-- resource of the kind is a normal case (a game without rail passenger
-- cars), not a repository that cannot be listed.
M.KINDS = { "vehicle", "running", "running_pass" }
M.SPEC = {
	vehicle = {
		rep = "modelRep", label = "vehicle models",
		holder = function(obj)
			local md = obj.metadata
			if md == nil or md.transportVehicle == nil then return nil end
			return md.cost
		end,
		read = function(h) return { price = h.price, priceScale = h.priceScale } end,
		nominalOf = M.nominalOf,
		integer = { price = true },
		factor = priceIndexOnly,
	},
	running = {
		rep = "modelRep", label = "vehicle running costs",
		holder = runningHolder(false),
		read = function(h) return { runningCosts = h.runningCosts } end,
		nominalOf = M.runningNominalOf,
		integer = { runningCosts = true },
		factor = priceIndexOnly,
	},
	running_pass = {
		rep = "modelRep", label = "rail passenger running costs",
		holder = runningHolder(true),
		read = function(h) return { runningCosts = h.runningCosts } end,
		nominalOf = M.runningNominalOf,
		integer = { runningCosts = true },
		factor = M.railPassFactor,
		mayBeEmpty = true,
	},
}

-- Two index values as equal: the state may hand a number back not quite
-- bit for bit, and a miss would rewrite everything every few seconds
function M.same(a, b)
	a, b = tonumber(a), tonumber(b)
	if a == nil or b == nil then return false end
	return math.abs(a - b) <= 1e-9 * math.max(math.abs(a), math.abs(b), 1)
end

-- The value to write for a nominal at the index P (an integer where the
-- engine keeps one).
function M.target(spec, nominal, P)
	if spec.integer[nominal.field] then return round(nominal.value * P) end
	return nominal.value * P
end

-- The ids getAll lists, unsorted, nil + why when it cannot be asked;
-- copied before anything else is asked of the engine.
local function allIds(rep, includeInvisible)
	local ok, ids = pcall(function()
		local all
		if includeInvisible then
			local okAll, a = pcall(rep.getAll, true)
			if okAll and type(a) == "table" then all = a end
		end
		if all == nil then all = rep.getAll() end
		-- a userdata map: pairs raises in 5.2 and walks nothing in LuaJIT
		if type(all) ~= "table" then error("getAll gave a " .. type(all), 0) end
		local out = {}
		for id in pairs(all) do out[#out + 1] = id end
		return out
	end)
	if not ok then return nil, "getAll failed: " .. tostring(ids) end
	return ids
end

local function byId(a, b)
	if type(a) == "number" and type(b) == "number" then return a < b end
	return tostring(a) < tostring(b)
end

-- a model's metadata when it is a vehicle, nil otherwise
local function vehicleMetadata(rep, id)
	local md = rep.get(id).metadata
	if md == nil or md.transportVehicle == nil then return nil end
	return md
end

local function isRailPassenger(md) return M.railPassenger(md.transportVehicle) == true end

-- The ids of every kind among ids ({ [kind] = sorted ids }) and how many
-- vehicles there were. Each model is got once, whatever the number of
-- kinds: this runs over every model of every mod within one update, at
-- each load and at the new year of a worker without the lists.
-- A model, or one kind's fields of it, that cannot be read is left out
-- alone: the other models and kinds are listed all the same.
local function sortOut(rep, ids)
	local lists, vehicles = {}, 0
	for _, kind in ipairs(M.KINDS) do lists[kind] = {} end
	for _, id in ipairs(ids) do
		local ok, md = pcall(vehicleMetadata, rep, id)
		if ok and md ~= nil then
			vehicles = vehicles + 1
			local obj = { metadata = md }
			-- left nil by a fault: the running kinds' holders ask again
			-- and fail for themselves, the price is not theirs to lose
			local okP, isPass = pcall(isRailPassenger, md)
			if not okP then isPass = nil end
			for _, kind in ipairs(M.KINDS) do
				local okH, h = pcall(M.SPEC[kind].holder, obj, isPass)
				if okH and h ~= nil then
					local list = lists[kind]
					list[#list + 1] = id
				end
			end
		end
	end
	for _, kind in ipairs(M.KINDS) do table.sort(lists[kind], byId) end
	return lists, vehicles
end

-- All kinds' ids in one go: { lists = { [kind] = ids } } or { why }.
-- Invisible ones count too: one made visible later would otherwise carry
-- the nominal while the state says the factor. getAll(true) is not how
-- vanilla calls it (post_run_util passes nothing), so a list without any
-- vehicle is tried again without the argument. One with vehicles is not,
-- whichever kind it leaves empty: the visible ones are among them already.
local function scan(rep)
	local ids, why = allIds(rep, true)
	local lists, vehicles
	if ids then
		lists, vehicles = sortOut(rep, ids)
		if vehicles > 0 then return { lists = lists } end
	end
	local ids2, why2 = allIds(rep, false)
	if ids2 then lists = sortOut(rep, ids2) end
	return { lists = lists, why = why or why2 }
end

-- The ids of a kind's resources, sorted, nil + why when none can be
-- listed. seen: a table the caller keeps for one pass over the kinds; the
-- first kind asked for scans the models, the others take their list (or
-- the reason there is none) from that scan. Without it: a scan of its own.
function M.ids(rep, kind, seen)
	local spec = M.SPEC[kind]
	if rep == nil then return nil, "no " .. spec.rep .. " here" end
	local found = seen and seen.found or scan(rep)
	if seen then seen.found = found end
	if found.lists == nil then return nil, found.why end
	local out = found.lists[kind]
	if #out > 0 or spec.mayBeEmpty then return out end
	return nil, "none among them"
end

-- Writes nominal x P to every resource of ids, the resources carrying
-- applied now, except those in carry ({ [tostring(id)] = the factor that
-- one carries }: the ones a write missed before). Returns { written,
-- byScale, left, failed, firstErr, carry, sample = { id, field, nominal,
-- now } } (sample: the first one written, for vehicles one with a price if
-- any, for the log; carry: the ones this write missed, with the factor
-- they still carry, nil when none, so the next write reads their nominal
-- back right).
function M.apply(rep, kind, ids, applied, P, carry)
	local spec = M.SPEC[kind]
	local r = { written = 0, byScale = 0, left = 0, failed = 0 }
	carry = type(carry) == "table" and carry or {}
	for _, id in ipairs(ids) do
		local key = tostring(id)
		local has = tonumber(carry[key]) or applied
		local ok, res = pcall(function()
			local h = spec.holder(rep.get(id))
			local nom = h ~= nil and spec.nominalOf(spec.read(h), has) or nil
			if nom == nil then return nil end
			local v = M.target(spec, nom, P)
			h[nom.field] = v
			return { field = nom.field, nominal = nom.value, now = v }
		end)
		if not ok then
			r.failed = r.failed + 1
			r.firstErr = r.firstErr or tostring(res)
			-- not written: it keeps what it had
			if not M.same(has, P) then
				r.carry = r.carry or {}
				r.carry[key] = has
			end
		elseif res == nil then
			r.left = r.left + 1
		else
			r.written = r.written + 1
			if res.field == "priceScale" then r.byScale = r.byScale + 1 end
			-- the sample must differ from its nominal, or it cannot tell a
			-- write that survived a load (a road's integer cost often rounds
			-- back to itself at an early index); then a model with its own
			-- price shows the index best
			res.score = (M.same(res.now, res.nominal) and 0 or 2) + (res.field == "priceScale" and 0 or 1)
			if r.sample == nil or res.score > r.sample.score then
				res.id = id
				r.sample = res
			end
		end
	end
	if r.sample then r.sample.score = nil end
	return r
end

-- Whether the resources still carry an earlier write although the load
-- stamp is new (a load that did not read them again): the resource of
-- sample ({ id, name, field, nominal, now }, kept from the last write)
-- still holds the written value, which is not its nominal. Only a guard,
-- and only for the same save loaded again: another save's state has
-- another sample value. The resources are read again at each load as far
-- as the price probe saw, and vanilla's applyCostScale at each postRunFn
-- would pile up its difficulty scale otherwise.
function M.stillWritten(rep, kind, sample)
	local spec = M.SPEC[kind]
	if type(sample) ~= "table" or rep == nil or spec == nil then return false end
	if M.same(sample.now, sample.nominal) then return false end
	local ok, v = pcall(function()
		if sample.name ~= nil and tostring(rep.getName(sample.id)) ~= tostring(sample.name) then return nil end
		return spec.holder(rep.get(sample.id))[sample.field]
	end)
	return ok and v ~= nil and M.same(v, sample.now)
end

-- The rail passenger cars the company has now (D-20261201-13): { n = the
-- cars (parts of a train, a multiple unit's each), depot = of them in a
-- depot, nominal = the nominal running costs a year of those out of a
-- depot }, nil when the vehicles cannot be listed. rep: the modelRep;
-- applied: the factor the rail passenger resources carry now (1: nominal).
-- For the bill's numbers and the read-only readout: an estimate (vanilla's
-- own maintenance-state and depot amounts and vehicle_aging's surcharge
-- are not in it).
function M.fleet(rep, applied, cache)
	if rep == nil then return nil end
	local CT = api.type.ComponentType
	local ok, list = pcall(engine.entitiesWith, CT.TRANSPORT_VEHICLE)
	if not ok then return nil end
	cache = cache or {}
	local inDepot = enumValue("TransportVehicleState", "IN_DEPOT")
	local out = { n = 0, depot = 0, nominal = 0 }
	for _, v in ipairs(list) do
		local tv = engine.getComp(v, CT.TRANSPORT_VEHICLE)
		local depot = inDepot ~= nil and field(tv, "state") == inDepot
		local parts = engine.vec(field(field(tv, "transportVehicleConfig"), "vehicles"))
		for i = 1, engine.maxn(parts) do
			local id = field(field(parts[i], "part"), "modelId")
			if id ~= nil then
				local c = cache[id]
				if c == nil then
					c = false
					local okM, md = pcall(function() return rep.get(id).metadata end)
					if okM and md ~= nil and M.railPassenger(field(md, "transportVehicle")) == true then
						local nom = M.runningNominalOf({ runningCosts = field(field(md, "maintenance"), "runningCosts") }, applied)
						c = { nominal = nom and nom.value or 0 }
					end
					cache[id] = c
				end
				if c then
					out.n = out.n + 1
					if depot then out.depot = out.depot + 1 else out.nominal = out.nominal + c.nominal end
				end
			end
		end
	end
	return out
end

-- AoM's game script as the engine names it (emission_factors/factors.lua)
M.AOM_GS = "hummer_age_of_mobility::/age_of_mobility.gs"

-- The read-only readout for the remote probe's eval (D-20261130-15; how
-- to call it: docs/price_index_ingame.md): nothing is written. What the
-- game script recorded per kind (factor, year, whether its stamp is this
-- load's), the share, the vehicle models per kind (rail passenger cars,
-- and why the other rail models are not: light rail, no seats, modes
-- unread), one rail passenger model's running costs now, the cars the
-- company has, and the last bill's numbers (month_summary.v).
function M.readout()
	local out = { share = M.RAIL_PASS_WAGE_SHARE }
	local okS, st = pcall(function()
		local e = api.engine.system.gameScriptSystem.getEntityForGameScript(M.AOM_GS)
		local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT)
		local t = c.state
		if type(t) ~= "table" then
			local n = c.state_native
			t = n ~= nil and n:asTable() or nil
		end
		return t
	end)
	local slice = okS and type(st) == "table" and type(st.f) == "table" and type(st.f.price_index) == "table" and st.f.price_index or nil
	if slice == nil then out.state = "not read: " .. tostring(okS and "no price_index slice" or st) end
	local okL, marker = pcall(function() return require("hummer_age_of_mobility::/core/load_marker.lua").read() end)
	local stamp = okL and type(marker) == "table" and marker.stamp ~= nil and tostring(marker.stamp) or nil
	local prices = slice and type(slice.prices) == "table" and slice.prices or {}
	for _, kind in ipairs(M.KINDS) do
		local e = prices[kind]
		if type(e) == "table" then
			out[kind] = { factor = tonumber(e.factor), year = e.year, thisLoad = stamp ~= nil and e.stamp == stamp }
		end
	end
	-- what the models carry now: a factor recorded under another load is
	-- not (the resources are nominal again until this load writes)
	out.factor_rail_pass = out.running_pass and out.running_pass.thisLoad and out.running_pass.factor or nil
	out.factor_other = out.running and out.running.thisLoad and out.running.factor or nil
	local rep = api.res and api.res.modelRep
	local models = { rail_pass = 0, other = 0, ["light rail"] = 0, ["no seats"] = 0, ["modes unread"] = 0 }
	local okA, all = pcall(function() return rep.getAll(true) end)
	if okA and type(all) == "table" then
		for id, name in pairs(all) do
			local okM, md = pcall(function() return rep.get(id).metadata end)
			local tv = okM and md ~= nil and field(md, "transportVehicle") or nil
			if tv ~= nil then
				local yes, why = M.railPassenger(tv)
				if yes then
					models.rail_pass = models.rail_pass + 1
					if out.sample == nil then
						out.sample = { id = id, name = name, runningCosts = field(field(md, "maintenance"), "runningCosts") }
					end
				elseif models[why] ~= nil then
					models[why] = models[why] + 1
				else
					models.other = models.other + 1
				end
			end
		end
	end
	out.models = models
	local applied = out.running_pass and out.running_pass.thisLoad and out.running_pass.factor or 1
	local f = M.fleet(rep, applied)
	if f then out.rail_pass_n, out.rail_pass_depot = f.n, f.depot end
	local ms = slice and type(slice.month_summary) == "table" and type(slice.month_summary.v) == "table" and slice.month_summary.v or nil
	if ms then
		out.last_bill = { factor_rail_pass = ms.factor_rail_pass, factor_other = ms.factor_other,
			rail_pass_n = ms.rail_pass_n, rail_pass_extra = ms.rail_pass_extra, price = ms.price, wage = ms.wage,
			-- the crew (D-20261216-09, D-20261216-17): the totals, by
			-- carrier, the factors, the months and the setting billed with
			fixed = ms.fixed, vehicles = ms.vehicles, crew_factor_road = ms.crew_factor_road,
			crew_factor_tram = ms.crew_factor_tram,
			months = ms.months, fixed_cost = ms.fixed_cost }
		for k, x in pairs(ms) do
			if type(k) == "string" and (k:match("^fixed_%l+$") or k:match("^vehicles_%l+$")) and k ~= "fixed_cost" then out.last_bill[k] = x end
		end
	end
	return out
end

return M
