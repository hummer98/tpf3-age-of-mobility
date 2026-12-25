-- The engine side of the industry upgrades: reading an industry (its
-- construction, step, resource and running booster), the full scan, the
-- rebuild and the bookings. Every call is in a pcall; a read that fails
-- gives nil (the caller skips that industry). Used by the game script
-- (update, handleEvent) and the GUI script (main thread), never from a
-- react render or step. No entity walk calls into the engine: the ids are
-- copied out first (engine.entitiesWith).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"

local M = {}

local function CT() return api.type.ComponentType end

-- the construction of an industry entity (a subconstruction); nil when
-- there is none (the engine answers -1)
function M.constructionOf(industry)
	local ok, c = pcall(api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction, industry)
	c = ok and tonumber(c) or nil
	if c and c >= 0 then return c end
	local ind = engine.getComp(industry, CT().INDUSTRY)
	c = ind and tonumber(ind.construction) or nil
	return (c and c >= 0) and c or nil
end

-- the industry entity of a construction (the subconstruction with INDUSTRY)
function M.industryOf(conComp)
	for _, sub in ipairs(engine.vec(conComp and conComp.subconstructions)) do
		if engine.exists(sub) and engine.getComp(sub, CT().INDUSTRY) then return sub end
	end
	return nil
end

-- a construction's params as a plain table (params_native when there is
-- one, as Industry Upgrades reads them)
function M.params(conComp)
	local ok, t = pcall(function()
		local src = conComp.params_native and conComp.params_native:asTable() or conComp.params
		local out = {}
		for k, v in pairs(src or {}) do out[k] = v end
		return out
	end)
	return ok and t or nil
end

-- per Lua state: what a construction resource tells (it does not change
-- during a game)
local resources = {}
-- (M.potential's, per industry entity)
local potentialOf = {}
function M.reset() resources = {}; potentialOf = {} end

local function plainStocks(list)
	local out = {}
	for _, s in ipairs(engine.vec(list)) do
		local ok, t = pcall(function() return { type = s.type, cargoType = s.cargoType, capacity = tonumber(s.capacity) } end)
		if ok then out[#out + 1] = t end
	end
	return out
end

local function plainRules(list)
	local out = {}
	for _, r in ipairs(engine.vec(list)) do
		local ok, t = pcall(function()
			local input = {}
			for i, set in ipairs(engine.vec(r.input)) do input[i] = engine.vec(set) end
			local output = {}
			for k, v in pairs(type(r.output) == "table" and r.output or {}) do output[k] = v end
			return { input = input, output = output, capacity = tonumber(r.capacity), booster = r.booster == true,
				boostFactor = tonumber(r.boostFactor), consumptionFactor = tonumber(r.consumptionFactor) }
		end)
		if ok then out[#out + 1] = t end
	end
	return out
end

-- one kind (pollution, noise) of an emissionConfig's main levels (or of
-- a list of levels), idle first; nil when an entry lacks it
local function emissionLevels(cfg, kind)
	if type(cfg) ~= "table" then return nil end
	local list = cfg.main or cfg
	local out = {}
	for i, e in ipairs(type(list) == "table" and list or {}) do
		local p = type(e) == "table" and tonumber(e[kind]) or nil
		if p == nil then return nil end
		out[i] = p
	end
	return #out >= 2 and out or nil
end

local function pollutionLevels(cfg)
	return emissionLevels(cfg, "pollution")
end

-- A cargo as the running stock list has it: the construction resource
-- names it ("::/cargos/coal/coal.cargo"), the engine's STOCK_LIST holds
-- the CargoTypeId (an integer); both become the id (storage.fitted
-- compares them). nil when it cannot be found.
function M.cargoId(c)
	if type(c) == "number" then return c end
	local ok, id = pcall(function() return api.res.cargoTypeRep.find(c) end)
	if ok and id ~= nil and id ~= -1 then return id end
	return nil
end

-- whether a cargo is one of this map's economy (wrap.cargoVisible: a
-- hidden one has a type but ends the game in a stock); where visibility
-- cannot be read, whether it has a type at all
function M.cargoVisible(c)
	local v = wrap.cargoVisible(c)
	if v ~= nil then return v end
	return M.cargoId(c) ~= nil
end

-- { wrapped, original, stocks, rules, levels, commercialCapacity,
-- industrialCapacity } of a construction file, nil when
-- the resource cannot be read
function M.resource(fileName)
	if type(fileName) ~= "string" then return nil end
	local r = resources[fileName]
	if r ~= nil then return r or nil end
	local ok, res = pcall(function()
		local rep = api.res.constructionRep
		local desc = rep.get(rep.find(fileName))
		local us = desc.updateScript
		local p = us and us.params or nil
		local slc = p and p.stockListConfig or nil
		local stocks = plainStocks(slc and slc.stocks)
		for _, s in ipairs(stocks) do s.id = M.cargoId(s.cargoType) end
		local entry = wrap.entry(us)
		return {
			wrapped = entry ~= nil,
			-- the original script our wrapper calls (groups.lua tells the
			-- industry by it, as the construction script does)
			original = entry and entry.original or nil,
			stocks = stocks,
			rules = plainRules(slc and slc.rules),
			levels = pollutionLevels(p and p.emissionConfig),
			-- the noise of the same levels: the booster step's ratio is
			-- not pollution's since build 40459 (recipe.factor)
			noiseLevels = emissionLevels(p and p.emissionConfig, "noise"),
			-- its person capacities as the original reads them
			-- (industryutil: the params' or these, commercial first; M.personCapacity)
			commercialCapacity = slc and tonumber(slc.commercialCapacity) or nil,
			industrialCapacity = slc and tonumber(slc.industrialCapacity) or nil,
			-- a raw industry's fields emit on their own (each field
			-- subconstruction with emissionConfig.field: industryutil,
			-- emissions.script.tl per sub entity)
			fieldLevels = pollutionLevels(p and p.emissionConfig and p.emissionConfig.field),
		}
	end)
	resources[fileName] = ok and res or false
	return ok and res or nil
end

-- The person capacity a construction's original builds (industryutil:
-- the commercial one from the params or the resource, else the industrial
-- one alike), nil when neither says one. params: the construction's; res:
-- M.resource's.
function M.personCapacity(params, res)
	params = type(params) == "table" and params or {}
	res = type(res) == "table" and res or {}
	return tonumber(params.commercialCapacity or res.commercialCapacity)
		or tonumber(params.industrialCapacity or res.industrialCapacity)
end

local function inputEnum()
	local ok, v = pcall(function() return api.type.enum.StockListType.InputStock end)
	return ok and v or nil
end

-- The running industry: { ours (rule index), running, other, producing,
-- workers, full (output stocks full), stocks = { { cargo id, lot, count,
-- capacity, perYear (lot x its rule's cycles a year, recipe.live's
-- rates) } } of ours, boost, boostRunning, boostStocks (the same for the
-- output boost's rule), all = { { cargo, capacity, input } } every stock
-- (storage.fitted) }, nil when its stock list cannot be read. now: game
-- time (ms).
function M.live(industry, now)
	local sl = engine.getComp(industry, CT().STOCK_LIST)
	if not sl then return nil end
	local rules = plainRules(sl.rules)
	local hist = {}
	for i, rd in ipairs(engine.vec(sl.ruleDatas)) do
		local h = {}
		for j, a in ipairs(engine.vec(rd.applyHistory)) do
			local ok, t = pcall(function() return { time = tonumber(a.time), interval = tonumber(a.interval) } end)
			if ok then h[j] = t end
		end
		hist[i] = h
	end
	local info = recipe.live(rules, hist, now)
	local okP, prod = pcall(api.engine.util.industry.getIndustryProductivityInfo, industry)
	if okP and prod then
		info.producing = prod.producing == true
		info.workers = prod.boostFromPersonCapacity == true
	end
	-- the worker bonus on: the productivity above 1 (vanilla's own test,
	-- industry_productivity_util.getIndustryProductivity > 1.0); a raw
	-- industry's boost needs it (raw_boost.lua, recipe.factor)
	pcall(function() info.workersOn = (tonumber(sl.modifiers.productivity) or 0) > 1.0 end)
	if info.workersOn == nil then info.workersOn = info.workers end
	-- a raw industry's boost (the food's booster, recipe.live boostFood)
	-- works only with AoM's workers script multiplying the bonus: above
	-- vanilla's own bonus, or at it with exactly the 10 arrivals where the
	-- boost's share is 0 (raw_boost.applied, D-20261214-05). Not so
	-- (another mod's workers script, Industry Upgrades' own, or not looked
	-- at yet) is no boost: no pollution of it, the card says so.
	-- boostArrived: the arrivals the workers script counts (lastVisitors),
	-- for recipe.factor to grow the boost's pollution with the same share
	-- of the level as the production (D-20261215-05)
	if info.boostFood then
		pcall(function()
			local w = M.workers(industry)
			info.boostArrived = w and w.visitors
			local potential = M.potential(industry)
			local p = tonumber(sl.modifiers.productivity)
			local v = rawBoost.applied(p, potential, w and w.visitors, info.boostRunning == true)
			if v ~= nil then info.boostApplied = v end
		end)
	end
	info.stocks = {}
	local stocks = engine.vec(sl.stocks)
	local enum = inputEnum()
	local outEnum
	pcall(function() outEnum = api.type.enum.StockListType.OutputStock end)
	-- output stocks full, as vanilla's emissions script tells it (the sum
	-- of their capacities equals the sum of their counts)
	local cap, used, hasOut = 0, 0, false
	for i, s in ipairs(stocks) do
		local isOut = false
		pcall(function() isOut = s.type == outEnum or s.type == "OUTPUT_STOCK" end)
		if isOut then
			hasOut = true
			local okC, n = pcall(api.engine.system.simEntityAtStockSystem.getStockCount, industry, i - 1)
			local c = 0
			pcall(function() c = tonumber(s.capacity) or 0 end)
			cap, used = cap + c, used + (okC and tonumber(n) or 0)
		end
	end
	info.full = hasOut and cap == used
	info.boostStocks = {}
	info.all = {}
	local pos = 0
	for i, s in ipairs(stocks) do
		local isIn = false
		pcall(function() isIn = s.type == enum or s.type == "INPUT_STOCK" end)
		local cargo, c
		pcall(function() cargo, c = s.cargoType, tonumber(s.capacity) end)
		info.all[#info.all + 1] = { cargo = cargo, id = M.cargoId(cargo), capacity = c, input = isIn }
		if isIn then
			pos = pos + 1
			for _, which in ipairs({ { info.ours and info.inputs, info.stocks, info.rates }, { info.boost and info.boostInputs, info.boostStocks, info.boostRates } }) do
				local lot = which[1] and which[1][pos]
				if lot then
					local okC, n = pcall(api.engine.system.simEntityAtStockSystem.getStockCount, industry, i - 1)
					local rate = type(which[3]) == "table" and tonumber(which[3][pos]) or recipe.RATE
					which[2][#which[2] + 1] = { cargo = cargo, lot = lot, count = okC and tonumber(n) or nil, capacity = c, perYear = lot * rate }
				end
			end
		end
	end
	return info
end

-- Vanilla's worker bonus of an industry (industry_productivity_util
-- .getPersonCapacityPotentialBoost), kept per Lua state: without a
-- workersBoostFactor it reseeds math.random by the construction's seed
-- (industry_productivity_util.tl:58-72), which vanilla does only when the
-- bonus comes or goes; read every look it would keep resetting the
-- state's random numbers. It does not change for an industry (the seed
-- stays through rebuilds; a new entity is a new key). nil when unreadable.
function M.potential(industry)
	if potentialOf[industry] ~= nil then return potentialOf[industry] end
	local ok, v = pcall(function()
		return tonumber(ug_require("::/industries/industry_productivity_util.tl").getPersonCapacityPotentialBoost(industry))
	end)
	if ok and v then potentialOf[industry] = v end
	return ok and v or nil
end

-- One industry: { industry, construction, fileName, name, step (pollution
-- control's), steps ({ [kind id] = step }), seed, closing, wrapped,
-- inputOff, params, resource }, nil when it is gone.
function M.read(industry)
	if not engine.exists(industry) then return nil end
	local ind = engine.getComp(industry, CT().INDUSTRY)
	if not ind then return nil end
	local con = M.constructionOf(industry)
	local cc = con and engine.getComp(con, CT().CONSTRUCTION) or nil
	if not cc then return nil end
	local params = M.params(cc) or {}
	local fileName
	pcall(function() fileName = cc.fileName end)
	local res = M.resource(fileName)
	local closing = false
	pcall(function() closing = (tonumber(ind.closureTimeStamp) or 0) > 0 end)
	return {
		industry = industry, construction = con, fileName = fileName, name = engine.nameOf(industry),
		step = pollution.step(params), steps = kinds.steps(params), seed = params.seed, closing = closing,
		wrapped = res ~= nil and res.wrapped or false, inputOff = wrap.inputOff(params),
		params = params, resource = res,
	}
end

-- pollution control's readout (pollution.readout) of an industry by its
-- entity, in the game's year, with its names; nil when it is gone. For
-- a remote tool's read-only eval (D-20261130-15): it only reads
function M.readout(industry, index)
	local r = M.read(industry)
	if not r then return nil end
	local out = pollution.readout(r.params, M.year(), index)
	out.industry, out.construction, out.name = r.industry, r.construction, r.name
	return out
end

-- the same, from the construction
function M.readConstruction(con)
	if not engine.exists(con) then return nil end
	local cc = engine.getComp(con, CT().CONSTRUCTION)
	local ind = cc and M.industryOf(cc) or nil
	return ind and M.read(ind) or nil
end

-- every industry (M.read), the ids copied out before any engine call
function M.scan()
	local out = {}
	local ok, list = pcall(engine.entitiesWith, CT().INDUSTRY)
	if not ok then return out, tostring(list) end
	for _, e in ipairs(list) do
		local r = M.read(e)
		if r then out[#out + 1] = r end
	end
	return out
end

-- The rebuild with other steps: the construction's params with ours set.
-- steps: { [kind id] = step } (the kinds left out keep theirs), or a number
-- for pollution control's. No callback (a game script may not pass one),
-- ignoreErrors false: a rebuild that would collide with anything is
-- skipped, never forced (Industry Upgrades). extra: more params to set
-- (the stock test's, stock_test.params), nil for none. true, or false and
-- why.
function M.rebuild(con, steps, extra)
	if type(steps) ~= "table" then steps = { [pollution.ID] = steps } end
	return pcall(function()
		local cc = api.engine.getComponent(con, api.type.ComponentType.CONSTRUCTION)
		if not cc then error("no construction") end
		local params = M.params(cc)
		if not params then error("params unreadable") end
		-- every kind's param written (an industry built before a kind
		-- existed has no key for it: the engine is not left to fill it)
		for _, kind in ipairs(kinds.LIST) do
			local step = steps[kind.ID]
			if step == nil then step = kind.step(params) end
			params[kind.PARAM_KEY] = kind.paramValue(step)
		end
		-- the year of this rebuild, which caps the steps the construction
		-- script builds (wrap.capYear: params.year is the year it was
		-- first built)
		params[wrap.YEAR_KEY] = M.year() or params[wrap.YEAR_KEY]
		for k, v in pairs(type(extra) == "table" and extra or {}) do params[k] = v end
		local p = api.engine.util.proposal.createProposalReplaceConstruction(con, params)
		if not p then error("no rebuild proposal") end
		api.cmd.sendCommand(api.cmd.makeWorldBuildProposalCmd(p, nil, false, false, false))
	end)
end

-- The running industry's stock list as plain tables: { stocks = { { type,
-- cargoType (CargoTypeId), capacity } }, rules = (as the resource's) },
-- nil when it cannot be read (the stock test's check after its rebuild)
function M.stockList(industry)
	local sl = engine.getComp(industry, CT().STOCK_LIST)
	if not sl then return nil end
	return { stocks = plainStocks(sl.stocks), rules = plainRules(sl.rules) }
end

-- a cargo's resource name ("::/cargos/steel/steel.cargo") from its
-- CargoTypeId or name, nil when it cannot be read
function M.cargoResName(c)
	if type(c) == "string" then return c end
	local ok, name = pcall(api.res.cargoTypeRep.getName, c)
	if ok and type(name) == "string" and name ~= "" then return name end
	return nil
end

-- the passengers' resource name, nil when it cannot be read
function M.passengerName()
	local ok, id = pcall(function() return api.res.cargoTypeRep.getPassengerCargoTypeId() end)
	return ok and id ~= nil and M.cargoResName(id) or nil
end

-- Books an amount on the player's account (negative = a cost), the way
-- vanilla books its marketing campaign and Industry Upgrades its upkeep:
-- maintenance, other (finances: general, upkeep other). No callback.
function M.book(amount)
	return pcall(function()
		local J = api.type.JournalEntry
		local entry = J.new()
		entry.amount = amount
		entry.time = -1
		entry.category.type = J.Type.MAINTENANCE
		entry.category.maintenance = J.Maintenance.OTHER
		api.cmd.sendCommand(api.cmd.makeJournalBookAssetCmd(api.engine.util.getPlayer(), entry, api.type.Vec3f.new(0, 0, 0)))
	end)
end

-- The production capacity a year of the industry as built (its stock
-- list's production rules, boosters left out: recipe.productionPerYear;
-- every rule the upgrades add is a booster, so none of ours counts),
-- nil when it cannot be read (a rule's output the engine does not hand
-- out as a table counts nothing; the caller falls back on the resource)
function M.capacity(industry)
	local ok, n = pcall(function()
		local sl = engine.getComp(industry, CT().STOCK_LIST)
		if not sl then return nil end
		return recipe.productionPerYear(plainRules(sl.rules))
	end)
	return ok and n or nil
end

-- The number of fields of a raw industry as built: its INDUSTRY level
-- (industryutil sets productionLevel to the field subconstructions added,
-- terminateConstructionHook), read like the built rules' capacity; 0
-- when it cannot be read
function M.fields(industry)
	local ok, n = pcall(function()
		local ind = engine.getComp(industry, CT().INDUSTRY)
		return ind and tonumber(ind.level) or nil
	end)
	n = ok and n or nil
	if not n or n ~= n or n < 0 then return 0 end
	return n
end

-- An industry's workers as vanilla counts its worker bonus: { capacity
-- (PERSON_CAPACITY), visitors (the arrivals by line it keeps, the workers
-- script's lastVisitors: industry_productivity_util.getVisitors) }, a field
-- nil when it cannot be read; nil for none. For the raw industries' boost
-- card and its applied verdict (raw_boost.lua: the bonus from 10, the
-- boost by the workers over 10, full at half the capacity).
function M.workers(industry)
	local out = {}
	pcall(function()
		local pc = api.engine.getComponent(industry, api.type.ComponentType.PERSON_CAPACITY)
		if pc then out.capacity = tonumber(pc.capacity) end
	end)
	pcall(function()
		local util = ug_require("::/industries/industry_productivity_util.tl")
		local v = util.getVisitors(industry)
		if type(v) == "table" then out.visitors = #v end
	end)
	if out.capacity == nil and out.visitors == nil then return nil end
	return out
end

-- The cargo shipped from an industry's output stocks a year (vanilla's
-- shipment figure, industry_util.calcAnnualShipment, read per output cargo
-- type as cargo_util's stock tendency does: bank.lua), nil when it cannot
-- be read. The stock util takes the industry's stock list entity.
function M.shipped(industry)
	local ok, n = pcall(function()
		local ind = api.engine.getComponent(industry, api.type.ComponentType.INDUSTRY)
		if not ind then return nil end
		local sl = ind.stockList
		local util = api.engine.util.stock
		local io = util.getInputsOutputsFromRules(sl)
		local total = 0
		for _, c in ipairs(engine.vec(io and io[2])) do
			total = total + (tonumber(util.getCargoTypeShippedPerYear(sl, c)) or 0)
		end
		return total
	end)
	return ok and n or nil
end

-- The cargo some industry on the map makes: { [CargoTypeId] = true }, the
-- outputs of every industry's rules as vanilla's stock util reads them
-- (getInputsOutputsFromRules, as M.shipped); boosters have no output, so
-- the cargo the upgrades consume never counts as made. Any industry
-- counts, near or far, served or not, the mod's own (strawberries) too.
-- nil and why when the industries cannot be listed (then nothing is held
-- back).
function M.makers()
	local ok, list = pcall(engine.entitiesWith, CT().INDUSTRY)
	if not ok then return nil, tostring(list) end
	local out, read = {}, 0
	for _, e in ipairs(list) do
		local ok = pcall(function()
			local ind = api.engine.getComponent(e, api.type.ComponentType.INDUSTRY)
			if not ind then error("no industry") end
			local io = api.engine.util.stock.getInputsOutputsFromRules(ind.stockList)
			for _, c in ipairs(engine.vec(io and io[2])) do
				local id = M.cargoId(c)
				if id ~= nil then out[id] = true end
			end
		end)
		if ok then read = read + 1 end
	end
	-- none of them readable is not "nothing is made": hold nothing back
	if #list > 0 and read == 0 then return nil, "no industry readable" end
	return out
end

-- the calendar year, nil when it cannot be read
function M.year()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

-- a cargo resource name or id -> its name in the game's language
function M.cargoName(c)
	local ok, name = pcall(function()
		local rep = api.res.cargoTypeRep
		local id = type(c) == "number" and c or rep.find(c)
		local t = rep.get(id)
		return t and t.name or nil
	end)
	if ok and type(name) == "string" and name ~= "" then return name end
	return pollution.short(c)
end

-- the player's money as industry_closure/world.lua reads it: nil when
-- there is no limit (vanilla's finance util says none), false when it
-- cannot be read (then the card does not hold the player back). Kept a
-- copy, not a require of the closure's world (that feature may be off):
-- change both together
function M.balance()
	local ok, b = pcall(function() return api.engine.util.finance.getPlayersBalance(api.engine.util.getPlayer()) end)
	if ok then
		if b == nil then return nil end
		if tonumber(b) then return tonumber(b) end
	end
	local okA, acc = pcall(function() return engine.getComp(api.engine.util.getPlayer(), CT().ACCOUNT) end)
	if okA and type(acc) ~= "nil" then
		local okB, v = pcall(function() return tonumber(acc.balance) end)
		if okB and v then return v end
	end
	return false
end

-- a cargo's icon as vanilla's windows show it (cargo_util.tl
-- getCargoIconById: the cargo type's icon), nil when it cannot be read
function M.cargoIcon(c)
	local ok, icon = pcall(function()
		local rep = api.res.cargoTypeRep
		local id = type(c) == "number" and c or rep.find(c)
		local t = rep.get(id)
		return t and t.icon or nil
	end)
	if ok and type(icon) == "string" and icon ~= "" then return icon end
	return nil
end

return M
