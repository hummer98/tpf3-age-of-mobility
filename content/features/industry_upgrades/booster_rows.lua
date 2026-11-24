-- Keeps our upgrades' booster rules out of vanilla's "Boosters" card in
-- the industry window (D-20261119-01). Our cards (view.lua, t = "boosters")
-- already show the same parts (icon, stock, bar, effect, tick), so the
-- vanilla rows only doubled them, and with stocks of their own size next
-- to ours (0/8 there, 0/100 on the card).
--
-- booster rows: the card makes one CargoBoosterRow per booster rule
--   (industry_eow.script.tl IndustryBoosters). The recipe is local to that
--   file, so it is found as the one wrapper of builtin.Row that is not
--   industry_react_util.WorkplacesBoosterRow (the workers' row, which
--   stays); anything else (none, or a second one another mod registered)
--   leaves the card as it is. Its replacement (react looks recipeReplace
--   up on every call) returns nothing for our rules, before the row's
--   recipe is called, so no node is made for it. Nothing either for a rule
--   that is gone: the card keeps its rule list from the step before
--   (useStepState), so right after a rebuild that removed one of ours it
--   renders that row once more, and vanilla's row then reads a rule that is
--   not there. The rules raw industries are built with (a coal mine's
--   tools) come before ours (recipe.addInputs appends), keep their indices
--   and stay.
-- boost: the production card turns green ("boosted") while
--   industry_util.getIndustryBoost is above 1. Pollution control's rule
--   needs a boostFactor above 0 (recipe.M.BOOST, x1.011), which made the
--   card green while the measure only consumed its cargo. The wrapped
--   function divides that factor out again. The output boost's factor is a
--   real production increase and stays in, and so do vanilla's and the
--   workers' boosts. Every caller of getIndustryBoost gets the value
--   without it (another mod's planner too: about 1% less where a measure
--   runs); vanilla's yearly production figure reads its own local copy
--   and keeps the +1.1%.
-- Our rules are told by their boostFactor alone (recipe.isOurs 0.01..0.05,
-- boost.isOurs: its mark, or 0.15 / 0.30 / 0.45 of before), not by the
-- construction: reading it on every row would cost. Another mod's
-- industry with a booster of exactly such a factor would lose its row
-- (none of the installed mods has one: theirs are 1.25 and more).
-- Another mod's replacement or wrap stays in the chain (ours wraps it, or
-- it wraps ours; Industry Upgrades does the same for its order rule). A
-- part that cannot be put in leaves the window as vanilla made it, with
-- one log line. The rows are hidden whatever the feature's setting: with
-- the feature off our rules are removed anyway (switching off rebuilds).
-- Pure: base's modules and react's internals come as arguments.
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"

local M = {}

M.PREFIX = "[AgeOfMobility] industry_upgrades: "
-- markers on base's patched modules: a second load of this script (the
-- GUI's Lua state is made again per load) does not wrap twice
M.ROWS_MARK = "__aomBoosterRowsHidden"
M.BOOST_MARK = "__aomPollutionBoostHidden"

-- a rule of the engine (userdata) read into a table, the fields the
-- marks need
local function plain(rule)
	if rule == nil then return nil end
	return { booster = rule.booster == true, boostFactor = tonumber(rule.boostFactor) }
end

-- whether a rule is one of ours: pollution control (recipe.isOurs) or the
-- output boost (boost.isOurs, its mark or a level of before)
function M.isOurs(rule)
	local r = type(rule) == "table" and rule or nil
	if not r then
		local ok, p = pcall(plain, rule)
		r = ok and p or nil
	end
	if not r or not r.booster then return false end
	return recipe.isOurs(r) or boost.isOurs(r)
end

-- a failing read is said once per GUI state (a cache, not game state):
-- otherwise every row would fall back to vanilla's without a trace
local readFailed = false

-- Whether vanilla's booster row for a rule shows nothing: one of ours, or
-- a rule that is gone. stockListOf(entity): the industry's stock list (the
-- engine's). A stock list that cannot be read keeps vanilla's row; say:
-- the log for the first failure.
function M.hidden(stockListOf, entity, ruleNumber, say)
	local ok, hide = pcall(function()
		local sl = stockListOf(entity)
		if not sl then return false end
		local rules = sl.rules
		local i = tonumber(ruleNumber)
		if not i or i < 1 or i > #rules then return true end
		return M.isOurs(plain(rules[i]))
	end)
	if not ok and not readFailed and say then
		readFailed = true
		pcall(say, M.PREFIX .. "booster rows: stock list unreadable, vanilla's rows shown: " .. tostring(hide))
	end
	return ok and hide == true
end

-- getIndustryBoost's result without pollution control's factor: its
-- ruleBoosts carry each booster's factor and whether it runs (read again
-- from the stock list would cost: the window calls it several times per
-- step). Anything odd leaves the result as it came.
function M.withoutPollutionBoost(result)
	pcall(function()
		local b = tonumber(result.boost)
		if not b then return end
		for _, rb in pairs(type(result.ruleBoosts) == "table" and result.ruleBoosts or {}) do
			local f = type(rb) == "table" and tonumber(rb.boostFactor) or nil
			if f and rb.boosted and recipe.isOurs({ booster = true, boostFactor = f }) then b = b / (1 + f) end
		end
		-- the division need not land on 1 exactly, and the window asks
		-- for "above 1"
		if math.abs(b - 1) < 1e-6 then b = 1 end
		result.boost = b
	end)
	return result
end

-- CargoBoosterRow's recipe id: the one wrapper of builtin.Row besides
-- WorkplacesBoosterRow
function M.rowId(react, builtin, industryReactUtil, internals)
	local rowId = react.GetRecipeId(builtin.Row)
	local workId = industryReactUtil and industryReactUtil.WorkplacesBoosterRow and react.GetRecipeId(industryReactUtil.WorkplacesBoosterRow)
	if not rowId or not workId then error("builtin.Row or WorkplacesBoosterRow not found", 0) end
	local found = {}
	for id, meta in pairs(internals.recipeMetas) do
		if type(meta) == "table" and meta.innerRecipeId == rowId and id ~= workId then found[#found + 1] = id end
	end
	if #found ~= 1 then error(#found .. " candidates for CargoBoosterRow", 0) end
	return found[1]
end

-- deps: { react, builtin, industryEow, industryReactUtil, internals
-- (react's _react), stockListOf(entity), say (the log, optional) }. True when put in now, false
-- when it was already; raises when base is not as expected.
function M.hideRows(deps)
	local eow = deps.industryEow
	if type(eow) ~= "table" then error("industry_eow not loaded", 0) end
	if eow[M.ROWS_MARK] then return false end
	local internals = deps.internals
	if type(internals) ~= "table" or type(internals.recipeReplace) ~= "table" or type(internals.originalRecipeFn) ~= "table"
		or type(internals.recipeMetas) ~= "table" then
		error("react internals not available", 0)
	end
	local id = M.rowId(deps.react, deps.builtin, deps.industryReactUtil, internals)
	-- another mod's replacement stays in the chain
	local makeRow = internals.recipeReplace[id] or internals.originalRecipeFn[id]
	if type(makeRow) ~= "function" then error("CargoBoosterRow has no recipe function", 0) end
	local stockListOf, say = deps.stockListOf, deps.say
	eow[M.ROWS_MARK] = true
	internals.recipeReplace[id] = function(params, ...)
		if type(params) == "table" and M.hidden(stockListOf, params.entity, params.ruleNumber, say) then return nil end
		return makeRow(params, ...)
	end
	return true
end

-- deps: { industryUtil }. As hideRows.
function M.hideBoost(deps)
	local util = deps.industryUtil
	if type(util) ~= "table" then error("industry_util not loaded", 0) end
	if util[M.BOOST_MARK] then return false end
	local get = util.getIndustryBoost
	if type(get) ~= "function" then error("industry_util.getIndustryBoost not found", 0) end
	util[M.BOOST_MARK] = true
	util.getIndustryBoost = function(...)
		return M.withoutPollutionBoost(get(...))
	end
	return true
end

M.PARTS = {
	{ name = "booster rows", install = M.hideRows },
	{ name = "production boost", install = M.hideBoost },
}

-- Puts every part in; one that fails is left out with a line (the window
-- keeps vanilla's look there), the others still go in. say(line): the log.
-- Returns the names put in.
function M.install(deps, say)
	local done = {}
	for _, part in ipairs(M.PARTS) do
		local ok, res = pcall(part.install, deps)
		if not ok then
			pcall(say, M.PREFIX .. "upgrades left in vanilla's " .. part.name .. ": " .. tostring(res))
		elseif res then
			done[#done + 1] = part.name
		end
	end
	if #done > 0 then pcall(say, M.PREFIX .. "upgrades kept out of vanilla's industry window: " .. table.concat(done, " and ")) end
	return done
end

return M
