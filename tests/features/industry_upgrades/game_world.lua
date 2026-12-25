-- The industry_upgrades tests' game world, shared by the test files
-- (industry_upgrades_test.lua and the files of later changes): the
-- vanilla-like construction data of a chemical plant and a coal mine, and
-- world2(), a mock world where industries can be built, rebuilt and read
-- as the wrapper builds them. Not a test file itself (no _test suffix):
-- dofile(...)(T) returns its parts.
return function(T)

local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local wrap = require "hummer_age_of_mobility::/features/industry_upgrades/wrap.lua"
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local storage = require "hummer_age_of_mobility::/features/industry_upgrades/storage.lua"
local stockTest = require "hummer_age_of_mobility::/features/industry_upgrades/stock_test.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"

local C = pollution.cargo

-- chemical_plant.con (build 40444): one input, two outputs
local function chemicalConfig()
	return {
		stocks = {
			{ type = "INPUT_STOCK", cargoType = C("chemicals"), capacity = 800 },
			{ type = "OUTPUT_STOCK", cargoType = C("dyes"), capacity = 300 },
			{ type = "OUTPUT_STOCK", cargoType = C("plastic"), capacity = 700 },
		},
		rules = { { input = { { 6 } }, output = { [C("dyes")] = 2, [C("plastic")] = 5 }, capacity = 30.41666667 * 4 } },
		industrialCapacity = 20,
	}
end

-- coal_mine.con: the tools booster of a raw industry (D-20261116-50)
local function coalConfig()
	return {
		stocks = {
			{ type = "INPUT_STOCK", cargoType = C("tools"), capacity = 100 },
			{ type = "OUTPUT_STOCK", cargoType = C("coal"), capacity = 400 },
		},
		rules = {
			{ input = { { 0 } }, output = { [C("coal")] = 16 }, capacity = 20 },
			{ input = { { 13 } }, output = {}, capacity = 4, booster = true },
		},
	}
end

local CHEM = { capacity = 7 * 30.41666667 * 4, pollution = 250 }

local EMISSIONS = { main = {
	{ noise = 2, pollution = 10 }, { noise = 20, pollution = 250 }, { noise = 40, pollution = 500 }, { noise = 60, pollution = 750 },
} }

local function con(config)
	return {
		isIndustry = true,
		params = { { key = "inputEnabled", values = { "Off", "On" }, defaultIndex = 2 } },
		updateScript = { fileName = "chemical_plant.script@updateFn",
			params = { stockListConfig = config or chemicalConfig(), emissionConfig = EMISSIONS, terminalConfig = { terminals = {} } } },
	}
end

-- what industryutil's updateFn returns, reduced to the parts we touch;
-- sizeFactor: the construction's params.sizeFactor, every production
-- rule's consumptionFactor (industryutil: 1 without one)
local function result(config, sizeFactor)
	local sub = { industry = { productionLevel = 1 }, stocks = {}, rules = {}, metadata = { emissions = EMISSIONS.main } }
	for i, s in ipairs(config.stocks) do sub.stocks[i] = { type = s.type, cargoType = s.cargoType, capacity = s.capacity } end
	for i, r in ipairs(config.rules) do
		-- shared input tables, as the original hands out its configuration
		sub.rules[i] = { input = r.input, output = r.output, capacity = r.capacity, booster = r.booster or false,
			boostFactor = r.booster and 1 or nil, consumptionFactor = not r.booster and (sizeFactor or 1) or nil }
	end
	return { subconstructions = { { models = {} }, sub } }
end

local FILE = "industries/chemical_plant/chemical_plant.con"

-- a world where industries can be built, rebuilt and read; w.industry(ind,
-- con, step, opts) adds one; w.rebuilds the proposals sent; w.journal the
-- bookings
local function world2()
	local w = T.mock.world()
	-- the module the game script will load (T.worker loads it afresh)
	local world = require "hummer_age_of_mobility::/features/industry_upgrades/world.lua"
	world.reset()
	w.rebuilds, w.journal, w.rulesOf, w.histories, w.counts, w.prod = {}, {}, {}, {}, {}, {}
	w.conOf = {}
	w.year = 1960
	w.add(0, "GAME_TIME", setmetatable({}, { __index = function() return w.gameTime end }))
	api.type.enum.StockListType = { InputStock = 0, OutputStock = 1 }
	api.type.JournalEntry = {
		new = function() return { category = {} } end,
		Type = { MAINTENANCE = "MAINTENANCE" }, Maintenance = { OTHER = "OTHER" },
	}
	api.type.Vec3f = { new = function() return {} end }
	api.cmd.makeWorldBuildProposalCmd = function(p, cb, a, b, c)
		T.eq(cb, nil, "no callback from a game script")
		return { kind = "build", p = p, flags = { a, b, c } }
	end
	api.cmd.makeJournalBookAssetCmd = function(player, entry) return { kind = "journal", player = player, entry = entry } end
	local send = api.cmd.sendCommand
	api.cmd.sendCommand = function(c)
		if c.kind == "build" then w.rebuilds[#w.rebuilds + 1] = c.p end
		if c.kind == "journal" then w.journal[#w.journal + 1] = c.entry.amount end
		send(c)
	end
	api.engine.util.proposal = { createProposalReplaceConstruction = function(c, params)
		if w.iterating then error("std::exception") end
		return { construction = c, params = params }
	end }
	api.engine.util.industry = { getIndustryProductivityInfo = function(e) return w.prod[e] or { producing = true } end }
	-- shipped a year by stock list (the industry entity here) and cargo name
	w.shipped = {}
	api.engine.util.stock = {
		getInputsOutputsFromRules = function(sl)
			if w.iterating then error("std::exception") end
			-- from the built rules, as the engine: our boosters have no
			-- output, so their cargo is never an output
			local ins, outs, seen = {}, {}, {}
			for _, r in ipairs(w.rulesOf[sl] or {}) do
				for c in pairs(r.output or {}) do
					if not seen[c] then seen[c] = true; outs[#outs + 1] = w.cargoId(c) end
				end
			end
			return T.mock.userdata({ T.mock.userdata(ins), T.mock.userdata(outs) })
		end,
		getCargoTypeShippedPerYear = function(sl, id)
			for name, n in pairs(w.shipped[sl] or {}) do
				if w.cargoId(name) == id then return n end
			end
			return 0
		end,
	}
	api.engine.system.streetConnectorSystem = { getConstructionEntityForSubconstruction = function(e)
		if w.iterating then error("std::exception") end
		return w.conOf[e] or -1
	end }
	api.engine.system.simEntityAtStockSystem = { getStockCount = function(e, i) return (w.counts[e] or {})[i] or 0 end }
	api.res.constructionRep = {
		find = function(name) return name end,
		get = function(name)
			if name == "industries/farm/farm.con" then
				-- a raw industry whose fields emit too (emissionConfig.field)
				return { updateScript = { fileName = wrap.WRAPPER, params = { [wrap.MARKER] = { original = "o", mod = wrap.MOD_ID },
					stockListConfig = chemicalConfig(), emissionConfig = { main = EMISSIONS.main,
						field = { { noise = 0, pollution = 0 }, { noise = 1, pollution = 3 }, { noise = 2, pollution = 6 }, { noise = 3, pollution = 9 } } } } } }
			end
			if name ~= FILE then error("no such construction " .. tostring(name)) end
			return { updateScript = { fileName = wrap.WRAPPER, params = { [wrap.MARKER] = { original = "o", mod = wrap.MOD_ID },
				stockListConfig = chemicalConfig(), emissionConfig = EMISSIONS } } }
		end,
	}
	-- as the engine: the running stock list holds CargoTypeIds (integers),
	-- the construction resource names its cargo
	local ids, names = {}, {}
	local function idOf(name)
		local k = pollution.short(name)
		if not ids[k] then names[#names + 1] = k; ids[k] = #names + 100 end
		return ids[k]
	end
	w.cargoId = idOf
	api.res.cargoTypeRep = {
		find = function(name) return idOf(name) end,
		get = function(id) return { name = "N:" .. tostring(names[id - 100]), icon = "I:" .. tostring(names[id - 100]) } end,
		getName = function(id) return names[id - 100] and C(names[id - 100]) or nil end,
		getPassengerCargoTypeId = function() return idOf("passengers") end,
	}
	-- one industry with its construction; step: the construction's param;
	-- the stock list follows the step as the wrapper builds it
	function w.industry(ind, c, step, opts)
		opts = opts or {}
		w.conOf[ind] = c
		local params = { seed = opts.seed or (c * 10), [pollution.PARAM_KEY] = pollution.paramValue(step),
			[boost.PARAM_KEY] = boost.paramValue(opts.boost or 0), [storage.PARAM_KEY] = storage.paramValue(opts.storage or 0) }
		if opts.inputOff then params.inputEnabled = 1 end
		-- a smaller industry (vanilla's params.sizeFactor, Maidstone's 0.538)
		params.sizeFactor = opts.sizeFactor
		-- the chosen cargo (choice.lua), as a rebuild left it: opts.choices
		-- every key, opts.choice pollution control's first slot alone
		for _, k in ipairs(choice.KEYS) do params[k] = (opts.choices or {})[k] end
		-- how a raw industry's boost is built (raw_boost.lua, U6)
		params[rawBoost.MODE_KEY] = (opts.choices or {})[rawBoost.MODE_KEY]
		params[rawBoost.FOODS_KEY] = (opts.choices or {})[rawBoost.FOODS_KEY]
		if opts.choice ~= nil then params[choice.SLOT_KEYS[1]] = opts.choice end
		-- the stock test's params (stock_test.lua), as a rebuild left them
		for k, v in pairs(opts.extra or {}) do params[k] = v end
		w.add(c, "CONSTRUCTION", { fileName = opts.fileName or FILE, params = params, subconstructions = T.mock.userdata({ c + 1, ind }) })
		w.add(c + 1, "SUBCONSTRUCTION", {})
		w.add(ind, "INDUSTRY", { construction = c, stockList = ind, level = opts.level, closureTimeStamp = opts.closing and 5 or 0 })
		local r = result(chemicalConfig(), opts.sizeFactor)
		-- as the wrapper builds it (kinds.APPLY, wrap.run: the industry by
		-- its construction file, its own stocks, the group in the params)
		local sub0 = recipe.industrySub(r)
		local ctx = recipe.context({ con = opts.fileName or FILE }, sub0)
		local applyParams = {}
		for k, v in pairs(params) do applyParams[k] = v end
		applyParams[pollution.GROUP_KEY] = groups.of(ctx.industry, sub0.stocks, sub0.rules, recipe.isInputStock)
		for _, kind in ipairs(kinds.APPLY) do
			local st = kind.step(params)
			if st > 0 then recipe.apply(r, st, kind, applyParams, ctx) end
		end
		stockTest.apply(r, params)
		local sub = r.subconstructions[2]
		local rules = {}
		for i, x in ipairs(sub.rules) do
			local sets = {}
			for j, s in ipairs(x.input) do sets[j] = T.mock.userdata(s) end
			rules[i] = { input = T.mock.userdata(sets), booster = x.booster, boostFactor = x.boostFactor, capacity = x.capacity,
				output = x.output, consumptionFactor = x.consumptionFactor }
		end
		local stocks = {}
		for i, s in ipairs(sub.stocks) do
			-- as the engine (create_proposal_data.cpp:1047): a stock of a cargo
			-- the map hides ends the game, so a test that hides one (by
			-- isVisible) fails on any proposal that would stock it
			local vis = api.res.cargoTypeRep.isVisible
			if vis and vis(idOf(s.cargoType)) == false then error("Assertion 'stk.m_cargoTypeRep->IsVisible(stock.cargoType)' failed: " .. tostring(s.cargoType)) end
			stocks[i] = { type = s.type == "INPUT_STOCK" and 0 or 1, cargoType = idOf(s.cargoType), capacity = s.capacity }
		end
		w.rulesOf[ind] = rules
		w.histories[ind] = w.histories[ind] or {}
		local datas = {}
		for i in ipairs(rules) do
			local h = w.histories[ind][i] or {}
			datas[i] = { applyHistory = T.mock.userdata(h) }
		end
		w.add(ind, "STOCK_LIST", { rules = T.mock.userdata(rules), ruleDatas = T.mock.userdata(datas), stocks = T.mock.userdata(stocks) })
	end
	-- the industry's construction params as w.industry's step and opts
	local function testParams(p)
		local out = {}
		for _, k in ipairs({ stockTest.PARAM_TOTAL, stockTest.PARAM_CARGO, stockTest.PARAM_ONE, stockTest.PARAM_RUN }) do out[k] = p[k] end
		return out
	end
	local function choicesOf(p)
		local out = {}
		for _, k in ipairs(choice.KEYS) do out[k] = p[k] end
		out[rawBoost.MODE_KEY] = p[rawBoost.MODE_KEY]
		out[rawBoost.FOODS_KEY] = p[rawBoost.FOODS_KEY]
		return out
	end
	local function again(ind)
		local p = w.components[w.conOf[ind]].CONSTRUCTION.params
		return pollution.step(p), { seed = p.seed, boost = boost.step(p), storage = storage.step(p), extra = testParams(p),
			choices = choicesOf(p), fileName = w.components[w.conOf[ind]].CONSTRUCTION.fileName, sizeFactor = p.sizeFactor }
	end
	-- our boosters of ind run (their last cycle not over at game time now):
	-- pollution control's (on), the output boost's (boostOn)
	function w.boost(ind, on, other, boostOn)
		w.histories[ind] = {}
		for i, r in ipairs(w.rulesOf[ind]) do
			local plain = { booster = r.booster, boostFactor = r.boostFactor }
			if (on and recipe.isOurs(plain)) or (boostOn and boost.isOurs(plain)) then
				w.histories[ind][i] = { { time = w.gameTime, interval = 1000 } }
			end
		end
		if other then w.histories[ind][1] = { { time = w.gameTime, interval = 1000 } } end
		local step, opts = again(ind)
		w.industry(ind, w.conOf[ind], step, opts)
	end
	-- the engine carries out the last rebuild sent: in place, or as a new
	-- construction and industry (newCon, newInd)
	function w.build(newInd, newCon)
		local p = assert(w.rebuilds[#w.rebuilds], "a rebuild sent")
		local old = p.construction
		local step = pollution.step(p.params)
		local opts = { seed = p.params.seed, boost = boost.step(p.params), storage = storage.step(p.params), extra = testParams(p.params),
			choices = choicesOf(p.params), fileName = w.components[old].CONSTRUCTION.fileName }
		local oldInd
		for i, c in pairs(w.conOf) do if c == old then oldInd = i end end
		if newCon then
			w.entities[old], w.entities[oldInd], w.entities[old + 1] = nil, nil, nil
			w.byType.INDUSTRY[oldInd] = nil
			w.conOf[oldInd] = nil
			w.industry(newInd, newCon, step, opts)
		else
			w.industry(oldInd, old, step, opts)
		end
	end
	-- somewhere on the map, industries making every cargo the upgrades ask
	-- for (D-20261117-43: a step whose cargo nobody makes is not offered);
	-- no construction, so the upgrades' scans pass it by. w.unmake(name)
	-- takes a cargo out of what it makes
	w.makerOut = {}
	for _, kind in ipairs({ pollution, boost }) do
		for _, st in ipairs(kind.STEPS) do
			for _, c in ipairs(st.cargo) do w.makerOut[c] = 1 end
			for _, c in ipairs(st.candidates or {}) do w.makerOut[c] = 1 end
			-- the boost's lists by group (D-20261120-26)
			for _, list in pairs(st.groups or {}) do
				for _, c in ipairs(list) do if c ~= boost.MATERIAL then w.makerOut[c] = 1 end end
			end
		end
		for _, c in ipairs(kind.SUBSTITUTES or {}) do w.makerOut[c] = 1 end
	end
	for _, c in ipairs(boost.MATERIALS) do w.makerOut[c] = 1 end
	-- every candidate of pollution control's tables (D-20261120-26)
	for _, t in pairs(pollution.TABLES) do
		for _, slot in ipairs(t) do
			for _, c in ipairs(slot.candidates) do w.makerOut[c] = 1 end
		end
	end
	-- fuel: the last replacement (pollution.pick)
	w.makerOut[C("fuel")] = 1
	w.add(7777, "INDUSTRY", { stockList = 7777 })
	w.rulesOf[7777] = { { output = w.makerOut } }
	function w.unmake(name) w.makerOut[C(name)] = nil end
	return w
end

return { chemicalConfig = chemicalConfig, coalConfig = coalConfig, CHEM = CHEM, EMISSIONS = EMISSIONS, con = con,
	result = result, FILE = FILE, world2 = world2 }
end
