-- The industry constructions' wrap: at load, the loadConstruction modifier
-- points every industry's updateScript at construction.script@updateFn of
-- this feature (M.patchCon) and keeps the original reference in the params
-- under M.MARKER. The other params stay at the top level: vanilla's postRun
-- filters updateScript.params.stockListConfig for the climate's cargo
-- (base/mod.script.tl). The step lives in a construction param
-- (pollution.PARAM_KEY, not modifiable after building), so a rebuild with
-- other params is all it takes to change it, and it stays through every
-- other rebuild.
-- At run time (M.run) the wrapper calls the original with its own params and
-- adds the step's stocks and rule to the result (recipe.apply).
--
-- Other wrappers: Industry Upgrades (stardorn, mod.io 6427516) wraps the
-- same way (its key "industryUpgrades", top-level params kept), so either
-- order nests: the outer one hands the inner one its params without its own
-- key. Ours is recognised by M.MARKER wherever it sits (our wrapper, or
-- inside another one's params), and an industry carrying it is never
-- wrapped again. Export Hub's hub (metadata.haryExportHub) is left out like
-- Industry Upgrades does: it sets its updateScript params anew in its
-- postRunFn, which drops the marker.
local kinds = require "hummer_age_of_mobility::/features/industry_upgrades/kinds.lua"
local recipe = require "hummer_age_of_mobility::/features/industry_upgrades/recipe.lua"
local stockTest = require "hummer_age_of_mobility::/features/industry_upgrades/stock_test.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"

local M = {}

M.MOD_ID = "hummer_age_of_mobility"
M.MARKER = "hummer_aom_industry_upgrades"
M.WRAPPER = "hummer_age_of_mobility::/features/industry_upgrades/construction.script@updateFn"
-- The game year of the game script's last rebuild (world.rebuild writes
-- it; undeclared, as choice.KEYS: it travels with every rebuild). The
-- construction's own params.year is the year it was first built, which a
-- rebuild carries on unchanged (the e2e of 2026-11-21: a forest of 1900
-- rebuilt in 1915 still said 1900) [measured], so it cannot tell the era
-- a level was fitted in.
M.YEAR_KEY = "hummer_aom_upg_year"

-- "steel_mill.script@updateFn" owned by "::/industries/steel_mill/steel_mill.con"
-- -> "::/industries/steel_mill/steel_mill.script@updateFn" (as Industry
-- Upgrades' core.absoluteRef)
function M.absoluteRef(ref, owner)
	if type(ref) ~= "string" then return nil end
	if ref:find("::", 1, true) then return ref end
	owner = type(owner) == "string" and owner or ""
	local ns, path = owner:match("^(.-)::(.*)$")
	if not ns then ns, path = "", owner end
	if ref:sub(1, 1) == "/" then return ns .. "::" .. ref end
	local dir = (path:gsub("\\", "/"):match("^(.*)/") or ""):gsub("^/+", "")
	if dir == "" then return ns .. "::/" .. ref end
	return ns .. "::/" .. dir .. "/" .. ref
end

-- our entry in a construction (resource or .con data)'s updateScript
-- params, nil when it is not wrapped by us
function M.entry(updateScript)
	local ok, e = pcall(function()
		local e = updateScript.params[M.MARKER]
		if type(e) == "table" and e.mod == M.MOD_ID then return e end
		return nil
	end)
	return ok and e or nil
end

-- the construction param of a kind's step. texts: { name, tooltip, none,
-- steps = { name... } } (already translated)
function M.param(kind, texts)
	texts = type(texts) == "table" and texts or {}
	local values = { texts.none or "-" }
	for i, s in ipairs(kind.STEPS) do values[#values + 1] = texts.steps and texts.steps[i] or s.name.en end
	return {
		key = kind.PARAM_KEY,
		name = texts.name,
		tooltip = texts.tooltip,
		values = values,
		defaultIndex = 1,
		uiType = "ComboBox",
		-- set by the rebuild from the industry window only
		postConstructionModifiable = false,
	}
end

-- The loadConstruction step. texts: { [kind id] = M.param texts }; opts:
-- { noPollution = true } while emission_factors is off (pollution control
-- is then not built in: its booster would only lift vanilla's emission
-- step; the other kinds still are). Returns what happened: "wrapped" (+ the
-- original reference), "again" (ours already, the param refreshed), or nil
-- and why it was left alone ("not an industry", "export hub", "no
-- updateScript").
function M.patchCon(fileName, data, texts, opts)
	if type(data) ~= "table" or not data.isIndustry then return nil, "not an industry" end
	if type(data.metadata) == "table" and data.metadata.haryExportHub then return nil, "export hub" end
	local us = data.updateScript
	if type(us) ~= "table" or type(us.fileName) ~= "string" or us.fileName == "" then return nil, "no updateScript" end
	local what, original = "again", nil
	if not M.entry(us) then
		if us.fileName == M.WRAPPER then
			-- our wrapper without its entry (another mod replaced the
			-- params): the original is unknown, wrapping again would point
			-- it at itself
			return nil, "our wrapper without its params"
		end
		local capture = {}
		for k, v in pairs(type(us.params) == "table" and us.params or {}) do capture[k] = v end
		original = M.absoluteRef(us.fileName, fileName)
		capture[M.MARKER] = { original = original, mod = M.MOD_ID }
		data.updateScript = { fileName = M.WRAPPER, params = capture }
		what = "wrapped"
	end
	local e = M.entry(data.updateScript)
	if e then
		e.noPollution = (type(opts) == "table" and opts.noPollution) and true or nil
		-- the construction file, which tells the industry's group when the
		-- original is another wrapper's script (groups.known)
		e.con = type(fileName) == "string" and fileName or nil
	end
	data.params = type(data.params) == "table" and data.params or {}
	for _, kind in ipairs(kinds.LIST) do
		local param = M.param(kind, type(texts) == "table" and texts[kind.ID] or nil)
		local found = false
		for i, p in ipairs(data.params) do
			if type(p) == "table" and p.key == kind.PARAM_KEY then
				data.params[i] = param
				found = true
			end
		end
		if not found then data.params[#data.params + 1] = param end
	end
	return what, original
end

------------------------------------------------------------------------
-- run time: construction.script@updateFn
------------------------------------------------------------------------

-- per Lua state: resolved originals, warnings given (rebuildable), each
-- cargo type's visibility (set at load, the same for the whole game)
local cache = { fns = {}, warned = {}, visible = {} }
function M.reset() cache = { fns = {}, warned = {}, visible = {} } end

-- Whether a cargo (resource name or CargoTypeId) is one of this map's
-- economy: the base's postRun hides every cargo whose categoryList does not
-- name it (base/mod.script.tl, cargoTypeRep.setVisible), and a stock of a
-- hidden one in a rebuild proposal ends the game (create_proposal_data.cpp:
-- 1047) [source, measured 2026-11-26]. find still gives a hidden cargo its
-- id (the base's own hasCargoType asks isVisible after it), so the id alone
-- does not tell. Read by isVisible, else by getAll() (visible ones only, by
-- default: res.d.tl); false for a cargo without a type; nil when neither
-- can be read here (no api: a test, or a script that has no resources).
function M.cargoVisible(c)
	local ok, v = pcall(function()
		local rep = api.res.cargoTypeRep
		local id = type(c) == "number" and c or rep.find(c)
		if id == nil or id < 0 then return false end
		local known = cache.visible[id]
		if known ~= nil then return known end
		local okV, vis = pcall(function() return rep.isVisible(id) end)
		if not (okV and type(vis) == "boolean") then
			vis = nil
			local okA, found = pcall(function()
				local all = rep.getAll()
				if all == nil then return nil end
				for k in pairs(all) do
					if k == id then return true end
				end
				return false
			end)
			if okA then vis = found end
		end
		if vis ~= nil then cache.visible[id] = vis end
		return vis
	end)
	if ok then return v end
	return nil
end

-- tests inject these
M.useFnImpl = nil
M.sayImpl = nil
M.visibleImpl = nil

local function say(key, msg, prefix)
	if cache.warned[key] then return end
	cache.warned[key] = true
	local f = M.sayImpl or (log and log.message) or print
	pcall(f, "[AgeOfMobility] " .. (prefix or "industry_upgrades: ") .. msg)
end

local function resolve(ref)
	local fn = cache.fns[ref]
	if fn then return fn end
	local useFn = M.useFnImpl
	if not useFn then useFn = ug_require("::/scripts/util.tl").useFn end
	fn = useFn(ref)
	if type(fn) ~= "function" then error("original construction script not found: " .. tostring(ref)) end
	cache.fns[ref] = fn
	return fn
end

-- The year whose technology caps the steps a build may have (the kinds'
-- unlocked), nil for no cap. The game script's rebuild: the year it wrote
-- (M.YEAR_KEY); it fits only what that year has, so the cap only guards.
-- A replace without it (params.upgrade: the engine's own extension of an
-- industry, or a rebuild from before the key) keeps the steps it has: its
-- params.year is when it was first built, and capping by it took a level
-- fitted later back to that year's (Lv2 of 1910 built as Lv1 on a map of
-- 1900, the e2e of 2026-11-21). A placement from the build menu (free
-- play; no upgrade) by its params.year, the year it is placed in
-- (D-20261115-28).
function M.capYear(params)
	if type(params) ~= "table" then return nil end
	local y = tonumber(params[M.YEAR_KEY])
	if y then return y end
	if params.upgrade then return nil end
	return tonumber(params.year)
end

function M.inputOff(params)
	local v = type(params) == "table" and params.inputEnabled or nil
	return v ~= nil and v ~= 2
end

-- The wrapped updateFn. capture: the updateScript params (ours under
-- M.MARKER), params: the construction's params. An error in our part hands
-- back the original result untouched (one line per Lua state); an error in
-- the original is the original's.
function M.run(capture, params)
	local own = type(capture) == "table" and capture[M.MARKER] or nil
	if type(own) ~= "table" or type(own.original) ~= "string" then
		error("industry_upgrades: wrapped construction without its original script")
	end
	local fn = resolve(own.original)
	local inner = {}
	for k, v in pairs(capture) do
		if k ~= M.MARKER then inner[k] = v end
	end
	local result = fn(inner, params)
	-- vanilla's "Input" switch off (industryutil: on is 2, or nil): no input
	-- stocks to add to (storage still enlarges the outputs)
	local inputOff = M.inputOff(params)
	-- the industry as the original built it, for the kinds' cargo: its
	-- group by the original's stem (else the construction file's, else its
	-- own stocks and rules, before any kind adds its own), its own stocks
	-- (groups.lua, D-20261120-26)
	local sub = recipe.industrySub(result)
	local ctx = recipe.context({ original = own.original, con = own.con }, sub)
	-- no stock of a cargo the map hides (recipe.apply), where this script
	-- can read it
	ctx.visible = M.visibleImpl or M.cargoVisible
	-- the group goes to the kinds in a copy of the params too (pollution
	-- control's table: the raw or the processing one); not written back, so
	-- no rebuild carries it
	local applyParams = {}
	for k, v in pairs(type(params) == "table" and params or {}) do applyParams[k] = v end
	applyParams[pollution.GROUP_KEY] = groups.of(ctx.industry, sub and sub.stocks, sub and sub.rules, recipe.isInputStock)
	local steps = {}
	for _, kind in ipairs(kinds.APPLY) do
		local step = kind.step(params)
		if (inputOff and kind.NEEDS_INPUT) or (own.noPollution and kind.NEEDS_FACTORS) then step = 0 end
		-- placed from the build menu (free play) with a step of a later
		-- era: no more than the year's technology (D-20261115-28; the
		-- year as M.capYear tells it)
		local year = M.capYear(params)
		if year and kind.unlocked then step = math.min(step, kind.unlocked(year)) end
		steps[kind] = step
		-- storage's step as built goes to the others: they size their
		-- stocks by it (recipe.apply, D-20261126-27), so a storage step cut
		-- here never enlarges them (the other kinds' params stay as sent:
		-- their cargo choices read them)
		if kind.applyTo then applyParams[kind.PARAM_KEY] = kind.paramValue(step) end
	end
	for _, kind in ipairs(kinds.APPLY) do
		local step = steps[kind]
		if step > 0 then
			local ok, res, needs, why = pcall(recipe.apply, result, step, kind, applyParams, ctx)
			if not ok then
				say("apply " .. kind.ID .. own.original, kind.ID .. " not added to " .. own.original .. ": " .. tostring(res))
			else
				result = res
				if not needs then say("skip " .. kind.ID .. own.original .. tostring(why), kind.ID .. " not added to " .. own.original .. ": " .. tostring(why)) end
			end
		end
	end
	-- the stock limit test (stock_test.lua, sent by hand): after every
	-- kind, so it pads what the upgrades built; one line per Lua state for
	-- each original and request (the script runs for every
	-- preview and rebuild)
	if stockTest.total(params) > 0 then
		local ok, res, info, why = pcall(stockTest.apply, result, params)
		local tag = "stock " .. own.original .. tostring(params[stockTest.PARAM_TOTAL]) .. tostring(params[stockTest.PARAM_CARGO]) ..
			tostring(params[stockTest.PARAM_ONE]) .. tostring(params[stockTest.PARAM_RUN])
		if not ok then
			say(tag, "not added to " .. own.original .. ": " .. tostring(res), "stock_test: ")
		elseif not info then
			result = res
			say(tag, "nothing added to " .. own.original .. ": " .. tostring(why), "stock_test: ")
		else
			result = res
			say(tag, string.format("built %s: %d stocks (wanted %d, had %d), added %d: %s; %d rules (%s), cargo from the %s",
				own.original, info.total, info.wanted, info.had, #info.added, stockTest.names(info.added), info.rules,
				info.one and "one test booster" or "a test booster a stock", info.source), "stock_test: ")
		end
	end
	return result
end

return M
