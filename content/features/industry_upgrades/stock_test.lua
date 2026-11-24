-- A test of the engine's limit on an industry's stocks (D-20261117-54),
-- sent by hand only: vanilla's industryutil asserts 5 for its own
-- industries, and the upgrades' last steps take a four-stock industry
-- (steel mill, refinery, food plant, vehicle factory) to 12. The event
-- pads an industry up to a given number of stocks along the upgrades' own
-- path: the construction's params (PARAM_TOTAL, PARAM_CARGO), a rebuild
-- (world.rebuild, createProposalReplaceConstruction), and the wrapper
-- adding the input stocks and boosters to the original's result
-- (wrap.run -> M.apply -> recipe.addInputs), after every kind's step,
-- without recipe.MAX_STOCKS.
-- The params go with every later rebuild, until a reset sets them back.
--
-- One booster per added stock by default, so a single cargo delivered shows
-- its rule working; { one = true } puts all of them into one rule, as the
-- upgrades do (an input set is AND: every cargo is needed). Their
-- boostFactor (M.BOOST) is a value of its own: above pollution control's
-- range (recipe.isOurs, 0.01..0.05), off the boost's mark (boost.isOurs),
-- above Industry Upgrades' order booster (< 0.01), under vanilla's 0.5.
-- The window shows it as +5.73 %, and M.isOurs tells it apart. The rest of
-- the upgrades take it for a booster not theirs (recipe.live: vanilla).
--
-- Result (a test game, 2026-11-17, an oil refinery only): 12, 14, 16, 18
-- and 19 stocks held (19 where the map ran out of cargo types), so
-- recipe.MAX_STOCKS went from a guessed 10 to 16.
-- Pure: no game API.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"

local M = {}

-- the react event (fired by hand, e.g. the remote tool's `event`) and the
-- game script event the industry window's card forwards it as
M.EV = "industry_upgrades.stock_test"
-- construction params (undeclared: they travel with the construction as
-- Industry Upgrades' carry params do): the stocks wanted in all (0: none),
-- the cargo to take them from (resource names, ";" between), one rule (1)
-- or one a stock (0)
M.PARAM_TOTAL = "hummer_aom_stock_test"
M.PARAM_CARGO = "hummer_aom_stock_test_cargo"
M.PARAM_ONE = "hummer_aom_stock_test_one"
-- which request a rebuild carried out (the game script's clock when it
-- was asked): a reset, or the same total again, is told from the
-- construction as it was
M.PARAM_RUN = "hummer_aom_stock_test_run"
M.BOOST = 0.0573
-- a typo must not ask for hundreds: every cargo of the game is fewer
M.MAX_TOTAL = 40
-- what each added stock holds and each cycle takes. The test counts
-- stocks, not their size: the size stays the 8 the limit was tried with
-- (2026-11-17), apart from the upgrades' own (recipe.stockSize)
M.LOT = 1
M.CAPACITY = 8

-- the upgrades' cargo of every climate first (pollution control's
-- substitutes: chemicals, glass, planks, ...), the order they are taken in
function M.preferred()
	local out = {}
	for _, c in ipairs(pollution.SUBSTITUTES) do out[#out + 1] = c end
	return out
end

-- vanilla's cargo (base/content/cargos, build 40444, passengers left out):
-- the list when the params carry none (the game script sends the map's)
M.VANILLA = {}
for _, n in ipairs({ "beverages", "books", "bricks", "cement", "chemicals", "clay", "clothes", "coal", "crude_oil",
	"dyes", "fabric", "fertilizer", "fish", "fuel", "furniture", "glass", "grain", "iron_ore", "logs", "machines",
	"meat", "paper", "planks", "plastic", "rubber", "sand", "sawdust", "sheet_metal", "steel", "stone",
	"tinned_food", "tires", "tools", "vegetables", "vehicles", "wool" }) do
	M.VANILLA[#M.VANILLA + 1] = pollution.cargo(n)
end

function M.isOurs(rule)
	if type(rule) ~= "table" or not rule.booster then return false end
	local b = tonumber(rule.boostFactor)
	return b ~= nil and math.abs(b - M.BOOST) < 1e-6
end

-- the stocks wanted in all, 0 for none (nil, 0, anything not a whole number
-- from 1 to MAX_TOTAL)
function M.total(params)
	local v = type(params) == "table" and tonumber(params[M.PARAM_TOTAL]) or nil
	if not v or v ~= v or v % 1 ~= 0 or v < 1 or v > M.MAX_TOTAL then return 0 end
	return v
end

function M.oneRule(params)
	return type(params) == "table" and tonumber(params[M.PARAM_ONE]) == 1
end

-- the cargo list of the params, nil when there is none
function M.cargoList(params)
	local s = type(params) == "table" and params[M.PARAM_CARGO] or nil
	if type(s) ~= "string" or s == "" then return nil end
	local out = {}
	for c in s:gmatch("[^;]+") do out[#out + 1] = c end
	return #out > 0 and out or nil
end

-- the params a rebuild carries: total 0 resets (the cargo cleared too);
-- run: the request's mark (M.PARAM_RUN)
function M.params(total, cargo, one, run)
	total = tonumber(total) or 0
	if total <= 0 then return { [M.PARAM_TOTAL] = 0, [M.PARAM_CARGO] = "", [M.PARAM_ONE] = 0, [M.PARAM_RUN] = run or 0 } end
	return { [M.PARAM_TOTAL] = total, [M.PARAM_CARGO] = table.concat(cargo or {}, ";"), [M.PARAM_ONE] = one and 1 or 0, [M.PARAM_RUN] = run or 0 }
end

-- the request a construction's params were last built for (0: none)
function M.run(params)
	return type(params) == "table" and tonumber(params[M.PARAM_RUN]) or 0
end

-- The cargo the game offers, in the order they are taken: the upgrades'
-- eight first, then the others (names: resource names of the cargo some
-- industry on the map makes, in the order given), each once, passengers
-- and nil left out. passenger: the passengers' resource name, if known.
function M.candidates(names, passenger)
	local out, seen = {}, {}
	local function add(c)
		if type(c) ~= "string" or c == "" then return end
		local k = pollution.short(c)
		if seen[k] or k == "passengers" or (passenger and k == pollution.short(passenger)) then return end
		seen[k] = true
		out[#out + 1] = c
	end
	for _, c in ipairs(M.preferred()) do add(c) end
	for _, c in ipairs(type(names) == "table" and names or {}) do add(c) end
	return out
end

-- count cargo from candidates that no stock of stocks holds, each once
function M.pick(stocks, candidates, count)
	local own = {}
	for _, st in ipairs(type(stocks) == "table" and stocks or {}) do
		if type(st) == "table" and st.cargoType ~= nil then own[pollution.short(st.cargoType)] = true end
	end
	local out = {}
	for _, c in ipairs(type(candidates) == "table" and candidates or {}) do
		if #out >= count then break end
		local k = pollution.short(c)
		if not own[k] then
			own[k] = true
			out[#out + 1] = c
		end
	end
	return out
end

-- Pads a construction result (in place) up to the params' total of stocks.
-- Returns result and { had, added = { cargo... }, total, rules, wanted,
-- source ("params" or "vanilla list") }, or result, nil and why ("no
-- test", "no industry", "input off", "already n stocks", "no cargo left").
-- A total the cargo cannot reach adds what it can (info.added shorter).
function M.apply(result, params)
	local wanted = M.total(params)
	if wanted == 0 then return result, nil, "no test" end
	local sub = recipe.industrySub(result)
	if not sub then return result, nil, "no industry" end
	local v = type(params) == "table" and params.inputEnabled or nil
	if v ~= nil and v ~= 2 then return result, nil, "input off" end
	sub.stocks = type(sub.stocks) == "table" and sub.stocks or {}
	sub.rules = type(sub.rules) == "table" and sub.rules or {}
	local had = #sub.stocks
	if had >= wanted then return result, nil, "already " .. had .. " stocks" end
	local list, source = M.cargoList(params), "params"
	if not list then list, source = M.candidates(M.VANILLA), "vanilla list" end
	local cargo = M.pick(sub.stocks, list, wanted - had)
	if #cargo == 0 then return result, nil, "no cargo left" end
	local needs = {}
	for i, c in ipairs(cargo) do needs[i] = { cargo = c, lot = M.LOT, capacity = M.CAPACITY } end
	local one = M.oneRule(params)
	recipe.addInputs(sub, needs, M.BOOST, not one)
	return result, { had = had, added = cargo, total = #sub.stocks, rules = #sub.rules, wanted = wanted, source = source, one = one }
end

-- "steel, machines" of a cargo list
function M.names(list)
	local out = {}
	for i, c in ipairs(type(list) == "table" and list or {}) do out[i] = pollution.short(c) end
	return table.concat(out, ", ")
end

return M
