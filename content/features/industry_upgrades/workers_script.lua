-- Vanilla's workers game script (base/content/industries/
-- industry_workers.script.tl, build 40444), line for line in Lua, but for
-- the arrivals it keeps: vanilla keeps 20 at most (KeepHistoryCount, a
-- local of the script, so only a copy can change it), and its worker
-- bonus wants half the person capacity, so an industry of more than 40
-- places could never have it. The raw industries' output boost raises the
-- capacity to 150 (raw_boost.lua, U6; D-20261120-26 item 8: 「到着の記録の
-- 上限 20 は外す」), so this keeps max(20, capacity) (raw_boost.historyCap):
-- an industry of vanilla's 20 counts exactly as before, every other the
-- arrivals its bonus can ask. And a raw industry with the boost through
-- workers and food (its construction's params, raw_boost.builds) gets its
-- worker bonus x (1 + the level's boost) while the food's booster runs
-- (raw_boost.productivity: both are needed, D-20261120-26's addition of
-- 2026-11-21), looked at on every arrival and every RAW_CHECK_S, as the
-- food stops and starts on its own. Every other industry is set exactly as
-- vanilla sets it. The state's shape stays vanilla's.
-- Sources: the bonus is the stock list's productivity modifier, which
-- vanilla sets to the potential boost or 1.0 by makeStockListSetModifiersCmd
-- (industry_workers.script.tl) [source]; that a larger one multiplies the
-- output alike is a [guess]. A booster runs while its last apply's time +
-- interval is not past (vanilla's industry_util getIndustryBoost; AoM's
-- recipe.running, seen in game) [source].
-- At load the loadGameScript modifier (industry_upgrades.lua, M.patch)
-- points the base's game script, industries/industry_workers.gs, at this
-- copy (workers.script.lua), as emission_factors/wrap.lua does with the
-- emissions script: the entry and its name stay the base's, so
-- industry_productivity_util, the industry window and the bonus read the
-- same state; no base file is overwritten, the feature switched off leaves
-- vanilla's, and another mod's replacement is seen and left alone.
-- Engine calls go through deps (M.deps: the game's; tests hand their own).
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"

local M = {}

-- the base game script, as the modifier's fileName ends (any prefix)
M.GS_PATH = "industries/industry_workers.gs"
-- its scripts as the base names them (relative to the .gs), and absolute
M.VANILLA = {
	["industry_workers.script@update"] = "update", ["::/industries/industry_workers.script@update"] = "update",
	["industry_workers.script@handleEvent"] = "handleEvent", ["::/industries/industry_workers.script@handleEvent"] = "handleEvent",
}
-- ours, content/features/industry_upgrades/workers.script.lua
M.OWN = {
	update = "hummer_age_of_mobility::/features/industry_upgrades/workers.script@update",
	handleEvent = "hummer_age_of_mobility::/features/industry_upgrades/workers.script@handleEvent",
}

function M.isWorkersGs(fileName)
	if type(fileName) ~= "string" then return false end
	local name = fileName:gsub("\\", "/")
	local s, e = name:find(M.GS_PATH, 1, true)
	if not s then return false end
	-- a whole path segment: "xindustries/..." is another file
	local before = name:sub(s - 1, s - 1)
	if before ~= "" and before ~= "/" and before ~= ":" then return false end
	local rest = name:sub(e + 1)
	return rest == "" or rest == ".lua"
end

-- The loadGameScript step: both scripts -> ours. Returns the script and
-- what happened: "wrapped", "again" (ours already), "foreign" (another
-- mod's script in either: left alone as a whole, as taking one of the two
-- would split the state's writers; Industry Upgrades' own worker script
-- among them) with that reference, or nil (not the workers script).
function M.patch(fileName, script)
	if type(script) ~= "table" or not M.isWorkersGs(fileName) then return script, nil end
	local refs, own = {}, 0
	for _, k in ipairs({ "update", "handleEvent" }) do
		local field = k .. "Script"
		local ref = type(script[field]) == "table" and script[field].fileName or nil
		if ref == M.OWN[k] then
			own = own + 1
		elseif ref ~= nil and M.VANILLA[ref] ~= k then
			return script, "foreign", ref
		end
		refs[k] = ref
	end
	if own == 2 then return script, "again" end
	for _, k in ipairs({ "update", "handleEvent" }) do
		local field = k .. "Script"
		local t = type(script[field]) == "table" and script[field] or {}
		t.fileName = M.OWN[k]
		script[field] = t
	end
	return script, "wrapped"
end

-- (M.HISTORY "vanilla" in raw_boost.lua keeps 20 without taking the
-- script back: a switch for the e2e)
-- the game's: api and the base's two modules, read when first needed
-- (by their base paths, "::/": from a mod's file a bare "/" may name the
-- mod's own folder, as wrap.lua takes "::/scripts/util.tl")
function M.deps()
	return {
		api = api,
		entityUtil = ug_require("::/scripts/entity_util.tl"),
		productivity = ug_require("::/industries/industry_productivity_util.tl"),
	}
end

local cached
local function get(deps)
	if deps then return deps end
	cached = cached or M.deps()
	return cached
end
-- per worker: the last look at the raw industries' food (os.time), and
-- each industry's vanilla bonus (potentialOf: reading it reseeds
-- math.random by the construction's seed, which vanilla does only when
-- the bonus comes or goes; it does not change for an industry)
local lastRawCheck
local potentialOf = {}
function M.reset() cached, lastRawCheck, potentialOf = nil, nil, {} end
local function potential(d, entity)
	if potentialOf[entity] == nil then
		local ok, v = pcall(d.productivity.getPersonCapacityPotentialBoost, entity)
		potentialOf[entity] = ok and tonumber(v) or false
	end
	return potentialOf[entity] or nil
end

-- the arrivals kept for an industry: its person capacity's (at least 20)
local function keep(d, entity)
	local cap
	pcall(function()
		local pc = d.api.engine.getComponent(entity, d.api.type.ComponentType.PERSON_CAPACITY)
		cap = pc and tonumber(pc.capacity) or nil
	end)
	return rawBoost.historyCap(cap)
end

-- A raw industry's boost through workers and food: { boost (the level's),
-- food (its booster runs now) }, nil for any other industry (no boost of
-- U6's: vanilla's bonus as vanilla sets it). now: game time. Second value:
-- the industry is one of AoM's (its params hold the boost's key), so a
-- productivity above vanilla's bonus there is ours, left behind. Third:
-- its params say U6's mode (raw_boost.MODE_KEY, kept with the boost taken
-- out: raw_boost.mode), so its capacity may have been the larger one.
function M.rawBoostOf(d, entity, now)
	local out, aom, u6 = nil, false, false
	pcall(function()
		local api = d.api
		local con = api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(entity)
		if con == nil or con < 0 then return end
		local cc = api.engine.getComponent(con, api.type.ComponentType.CONSTRUCTION)
		local params = cc and (cc.params_native and cc.params_native:asTable() or cc.params) or nil
		aom = type(params) == "table" and params[boost.PARAM_KEY] ~= nil
		u6 = aom and params[rawBoost.MODE_KEY] == rawBoost.WORKERS
		local step = boost.step(params)
		if step == 0 or not rawBoost.builds(groups.RAW, params) then return end
		local sl = api.engine.getComponent(entity, api.type.ComponentType.STOCK_LIST)
		if not sl then return end
		local datas = engine.vec(sl.ruleDatas)
		local food = false
		for i, r in ipairs(engine.vec(sl.rules)) do
			local f = tonumber(r.booster and r.boostFactor or nil)
			if f and math.abs(f - rawBoost.FOOD_FACTOR) < 1e-5 then
				local h = datas[i] and engine.vec(datas[i].applyHistory) or {}
				local last = h[#h]
				local t, iv = last and tonumber(last.time), last and tonumber(last.interval)
				if t and iv and now and t + iv >= now then food = true end
			end
		end
		out = { boost = boost.STEPS[step].boost, food = food }
	end)
	return out, aom, u6
end

local function send(d, entity, p)
	local newModifiers = d.api.type.StockList.Modifiers.new()
	newModifiers.productivity = p
	d.api.cmd.sendCommand(d.api.cmd.makeStockListSetModifiersCmd(entity, newModifiers))
end

-- a raw industry of U6: the productivity raw_boost.productivity says, sent
-- when it differs from what it has
local function setRaw(d, entity, numVisitors, rb)
	local util = d.productivity
	local want = rawBoost.productivity(util.isIndustryWorkersBoosted(entity, numVisitors),
		potential(d, entity), rb.food, rb.boost)
	if math.abs((tonumber(util.getIndustryProductivity(entity)) or 0) - want) > 1e-6 then send(d, entity, want) end
end

-- An AoM industry without the raw boost now (taken out, moved to the
-- bridge, the feature switched off) whose productivity is still above
-- vanilla's bonus: back to the bonus (boosted) or 1.0. With both, every
-- way to vanilla's verdict: also up to the bonus a larger capacity held
-- back, once the capacity is vanilla's again (vanilla's script looks only
-- at an arrival or when the oldest arrival expires, so it would wait for
-- the next one: 13 arrivals at 20 places stayed at 1.0 after the rebuild,
-- the e2e of 2026-11-21). both only for an industry that had U6's
-- capacity, so a productivity another mod sets at or under the bonus of
-- an AoM industry is not fought over. Only AoM's industries. true when
-- sent.
function M.restore(d, entity, boosted, both)
	local util = d.productivity
	local pot = potential(d, entity)
	local okP, p = pcall(util.getIndustryProductivity, entity)
	p = okP and tonumber(p) or nil
	if not p then return false end
	local want
	if both then
		want = 1.0
		if boosted then
			want = pot
			if not want then return false end
		end
		if math.abs(p - want) <= 1e-6 then return false end
	else
		if not pot or p <= pot + 1e-6 then return false end
		want = boosted == false and 1.0 or pot
	end
	send(d, entity, want)
	return true
end

-- Switched off (industry_upgrades' onDisable, before its rebuild gives the
-- industry its vanilla capacity back): the productivity vanilla's script
-- will count for it at that capacity, now. Vanilla's script keeps 20
-- arrivals of the last two years at most, so they count up to 20 (this
-- copy kept up to the larger capacity). capacity: the industry's vanilla
-- person capacity; now: game time. true when sent.
function M.backToVanilla(d, entity, capacity, now)
	local util = d.productivity
	local okV, list = pcall(util.getVisitors, entity)
	local cutoff = tonumber(now) and (tonumber(now) - (tonumber(util.workersTimeIntervalMax) or 0)) or nil
	local n = 0
	for _, v in ipairs(okV and type(list) == "table" and list or {}) do
		local t = type(v) == "table" and tonumber(v.time) or nil
		if cutoff == nil or (t and t >= cutoff) then n = n + 1 end
	end
	n = math.min(n, rawBoost.VANILLA_HISTORY)
	local need = rawBoost.workersNeeded(capacity)
	return M.restore(d, entity, need ~= nil and n > 0 and n >= need, true)
end

local function updateIndustryProductivity(d, entity, numVisitors, now)
	local rb, aom = M.rawBoostOf(d, entity, now)
	if rb then return setRaw(d, entity, numVisitors, rb) end
	local util = d.productivity
	local shouldBeBoosted = util.isIndustryWorkersBoosted(entity, numVisitors)
	local isBoosted = util.getIndustryProductivity(entity) > 1.0
	if shouldBeBoosted ~= isBoosted then
		local newProductivity = shouldBeBoosted and util.getPersonCapacityPotentialBoost(entity) or 1.0
		local newModifiers = d.api.type.StockList.Modifiers.new()
		newModifiers.productivity = newProductivity
		d.api.cmd.sendCommand(d.api.cmd.makeStockListSetModifiersCmd(entity, newModifiers))
	elseif shouldBeBoosted and aom then
		-- (not vanilla's) a raw boost taken out leaves the bonus x its boost
		-- behind (M.restore)
		M.restore(d, entity, true)
	end
end

function M.update(_userParams, state, dt, deps)
	local d = get(deps)
	local api = d.api
	if not state:hasEventSubscriptions() then
		state:subscribeToEvent("OnToArriveAtDestination")
	end
	if dt == 0.0 then
		return
	end
	local state2 = state:get()
	if not state2 then
		return
	end
	if not state2.industriesState then
		return
	end
	local gameTime = api.engine.getComponent(api.engine.util.getWorld(), api.type.ComponentType.GAME_TIME)
	local cutoffTime = gameTime.gameTime - d.productivity.workersTimeIntervalMax
	local stateChanged = false
	for entity, industryState in pairs(state2.industriesState) do
		if api.engine.entityExists(entity) and api.engine.getComponent(entity, api.type.ComponentType.PERSON_CAPACITY)
			and (not api.engine.getComponent(entity, api.type.ComponentType.TOWN_BUILDING)) then
			local hasPendingVisitors = industryState.pendingVisitors and #industryState.pendingVisitors > 0
			local lastVisitorValid = industryState.lastVisitors == nil or #industryState.lastVisitors == 0 or
				industryState.lastVisitors[#industryState.lastVisitors].time >= cutoffTime
			if hasPendingVisitors or not lastVisitorValid then
				local pendingVisitors = industryState.pendingVisitors or {}
				table.sort(pendingVisitors, function(a, b) return a.time > b.time end)
				if industryState.lastVisitors == nil then
					industryState.lastVisitors = {}
				end
				if industryState.pendingVisitors == nil then
					industryState.pendingVisitors = {}
				end
				local keepCount = keep(d, entity)
				local newLastVisitors = pendingVisitors
				industryState.pendingVisitors = {}
				for i = 1, #industryState.lastVisitors do
					local currentVisitor = industryState.lastVisitors[i]
					if currentVisitor.time < cutoffTime or #newLastVisitors >= keepCount then
						break
					end
					local foundPendingVisitor = false
					for _, pendingVisitor in ipairs(pendingVisitors) do
						if d.entityUtil.entityEquals(pendingVisitor.entity, currentVisitor.entity) then
							foundPendingVisitor = true
						end
					end
					if not foundPendingVisitor then
						table.insert(newLastVisitors, industryState.lastVisitors[i])
					end
				end
				industryState.lastVisitors = newLastVisitors
				updateIndustryProductivity(d, entity, #newLastVisitors, gameTime.gameTime)
				stateChanged = true
			end
		else
			state2.industriesState[entity] = nil
			stateChanged = true
		end
	end
	-- the raw industries' food, every RAW_CHECK_S (os.time: the game
	-- script's clock): set again by what the record holds now
	local t = os.time()
	if lastRawCheck == nil or t < lastRawCheck or t - lastRawCheck >= rawBoost.RAW_CHECK_S then
		lastRawCheck = t
		for entity, industryState in pairs(state2.industriesState) do
			if api.engine.entityExists(entity) then
				local rb, aom, u6 = M.rawBoostOf(d, entity, gameTime.gameTime)
				if rb then
					setRaw(d, entity, #(industryState.lastVisitors or {}), rb)
				elseif aom then
					-- a boost taken out since: not left above vanilla's bonus;
					-- one of U6's (its capacity back to vanilla's) set to
					-- vanilla's verdict at the capacity it has now, up too
					M.restore(d, entity, d.productivity.isIndustryWorkersBoosted(entity, #(industryState.lastVisitors or {})), u6)
				end
			end
		end
	end
	if stateChanged then
		state:set(state2)
	end
end

function M.handleEvent(_userParams, state, _src, id, name, param, deps)
	if id == "SimPersonSystem" and name == "OnToArriveAtDestination" then
		local d = get(deps)
		local api = d.api
		local state2 = nil
		local entities = param.entities
		for _, entity in ipairs(entities) do
			local simPerson = api.engine.getComponent(entity, api.type.ComponentType.SIM_PERSON)
			local traveledByLines = simPerson.lastMoveMode == api.type.enum.MoveMode.LINES
			if simPerson.targetOrAtEntity >= 0 and traveledByLines and
					(not api.engine.getComponent(simPerson.targetOrAtEntity, api.type.ComponentType.TOWN_BUILDING)) and
					api.engine.getComponent(simPerson.targetOrAtEntity, api.type.ComponentType.PERSON_CAPACITY) then
				local gameTime = api.engine.getComponent(api.engine.util.getWorld(), api.type.ComponentType.GAME_TIME)
				if state2 == nil then
					state2 = state:get()
				end
				if not state2.industriesState then
					state2.industriesState = {}
				end
				local industryState = state2.industriesState[simPerson.targetOrAtEntity]
				if not industryState then
					industryState = {
						lastVisitors = {},
						pendingVisitors = {},
					}
					state2.industriesState[simPerson.targetOrAtEntity] = industryState
				end
				local pendingVisitors = industryState.pendingVisitors
				if pendingVisitors == nil then
					pendingVisitors = {}
				end
				pendingVisitors[#pendingVisitors + 1] = {
					time = gameTime.gameTime,
					entity = d.entityUtil.makeEntityAndRevision(entity),
				}
				industryState.pendingVisitors = pendingVisitors
			end
		end
		if state2 then
			state:set(state2)
		end
	end
end

return M
