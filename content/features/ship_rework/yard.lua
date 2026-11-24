-- Ship rework, stage 2, part 1 (D-20261123-21, its specification section
-- 1): the container yard, a new module of the harbour (harbor_modular) on
-- the large pier's slot. Large ships (SHIP) only, goods (GOODS) loaded and
-- unloaded at x8 over 100 m, from 1966; the player builds it anew (a pier
-- already standing is not changed, D-20261122-06). Pure Lua (no api): the
-- module file (stations/water/aom_container_yard.module.lua) holds the
-- definition, its update script (yard.script.lua) only finds base's
-- function and hands it to M.wrapUpdateFn here.
--
-- Interface:
--   M.loadModule(fileName, data, ctx) -> data
--     the feature's loadModule modifier: the yard's module gets its years
--     (the file carries -1 / -1, base's way of keeping a module out of the
--     menu, so with the feature off, when no modifier of AoM runs, the
--     yard never shows). Any other module is left untouched.
--   M.wrapUpdateFn(original, say) -> updateFn
--     the yard's updateFn: base's large pier (original), then its terminal
--     and, if M.YARD.shipLanesOnly, its ship lane changed (below). say(key, msg): a line for what
--     went wrong, once per key; nothing is said when all went well.
--
-- How the large pier is built (base build 40444, stations/water/
-- modules.script.lua updateFnMediumPier and harbor_modular.script.lua):
-- the updateFn only registers result.addModuleData[slotId]; the harbour
-- runs those callbacks inside its terminateConstructionHook, and there the
-- callback adds the berth's model (tn_medium_pier_passenger*.mdl) and one
-- terminal to result.passengerStation.terminalGroups, its transportModes
-- taken from the module's params (modelToTerminal). At the very end of the
-- same hook the harbour adds the lanes (legacytransportnetworks
-- .addLaneLists), looked up by the model's name in a table local to base:
-- a model of our own would get no lane, so the berth keeps base's model and
-- its ship lane's modes are changed once the hook is through. The lanes'
-- mode tables are base's shared data (every large pier uses them): a lane
-- gets a new table, never an edit of the one it holds.
-- Measured on 2026-11-22 with test piers (r12 B14: terminal and ship lane
-- SHIP only, small ships turned away; ship_large B19: cargoTransferSpeeds
-- GOODS x8 L100, vehicleCompatibility 8 and totalPenalty 0.125 for goods,
-- totalPenalty 4 for bulk cargo). Both on one pier are not measured yet
-- (the e2e of this stage). A terminal with passengers = false took no goods
-- (e2e 2026-11-23): M.YARD.passengers is true, base's own value. With
-- the ship lane SHIP only, a Tora at the yard stayed "Arrived" / "Loading"
-- and kept its fish (e2e 2026-11-23): M.YARD.shipLanesOnly is false.
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"

local M = {}

-- The yard's numbers (year, x8, 100 m, modes, costs): table.lua's M.YARD,
-- the one table of ship_rework's numbers, which the 1966 event reads too.
M.YARD = tbl.YARD

-- base's large pier, which the yard's updateFn runs first
M.VANILLA_UPDATE = "::/stations/water/modules.script@mediumPier.updateFn"

-- the yard's module, whichever prefix the engine gives the name
M.MODULE_PATTERN = "stations/water/aom_container_yard%.module"

-- the berth models base's large pier adds (one per neighbour variant:
-- "_dual", "_l", "_r"); the harbour finds their lanes by these names
M.BERTH_MODEL_PATTERN = "^/stations/water/models/tn_medium_pier_passenger[%w_]*%.mdl$"

local function copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = copy(v) end
	return out
end

-- a new table per call: every terminal its own
function M.cargoTransferSpeeds()
	return {
		{
			cargoTypeSet = { cargoClassesIncluded = copy(M.YARD.cargoClasses) },
			loadSpeedModifier = M.YARD.loadSpeedModifier,
			length = M.YARD.length,
		},
	}
end

function M.isYardModule(fileName)
	if type(fileName) ~= "string" then return false end
	local s, e = fileName:find(M.MODULE_PATTERN)
	if not s then return false end
	-- "stations" starts the path or follows "/" or the "::" of a prefix
	local before = s > 1 and fileName:sub(s - 1, s - 1) or ""
	if before ~= "" and before ~= "/" and before ~= ":" then return false end
	local rest = fileName:sub(e + 1)
	return rest == "" or rest == ".lua"
end

function M.isBerthModel(model)
	return type(model) == "string" and model:find(M.BERTH_MODEL_PATTERN) ~= nil
end

------------------------------------------------------------------------
-- load time
------------------------------------------------------------------------

function M.loadModule(fileName, data, ctx)
	if not M.isYardModule(fileName) or type(data) ~= "table" then return data end
	data.availability = { yearFrom = M.YARD.yearFrom, yearTo = 0 }
	if ctx and ctx.log then ctx.log.info(tostring(fileName) .. ": container yard from " .. M.YARD.yearFrom) end
	return data
end

------------------------------------------------------------------------
-- construction (the yard's updateFn)
------------------------------------------------------------------------

local function terminalGroups(result)
	local st = type(result) == "table" and result.passengerStation or nil
	return type(st) == "table" and type(st.terminalGroups) == "table" and st.terminalGroups or nil
end

-- the terminals the large pier's callback appended (index > before): goods
-- at x8, large ships only; passengers as M.YARD says. Returns how many.
function M.fixTerminals(groups, before)
	if type(groups) ~= "table" then return 0 end
	local n = 0
	for i = (tonumber(before) or 0) + 1, #groups do
		local t = groups[i]
		if type(t) == "table" then
			t.cargoTransferSpeeds = M.cargoTransferSpeeds()
			-- the module's params say SHIP already; set again so the yard
			-- stays large ships only if those params ever lose it
			t.transportModes = copy(M.YARD.modes)
			-- written only to take passengers out: true leaves base's own
			-- value, as on a plain large pier
			if M.YARD.passengers == false then t.passengers = false end
			n = n + 1
		end
	end
	return n
end

local function holds(sub, inst)
	for _, m in ipairs(type(sub) == "table" and type(sub.models) == "table" and sub.models or {}) do
		if m == inst then return true end
	end
	return false
end

local function isShipLane(modes)
	for _, m in ipairs(type(modes) == "table" and modes or {}) do
		if m == "SHIP" or m == "SMALL_SHIP" then return true end
	end
	return false
end

-- After the harbour made its lanes: the ship lanes of model instance inst
-- (in the subconstruction holding it, placed at its transf: addLaneLists
-- gives each lane its model's transf) get the yard's modes. The berth's
-- PERSON lanes and every other model's lanes are kept. Returns how many
-- lanes changed.
function M.setShipLanes(subconstructions, inst)
	if type(subconstructions) ~= "table" or type(inst) ~= "table" or inst.transf == nil then return 0 end
	local n = 0
	for _, sub in ipairs(subconstructions) do
		if holds(sub, inst) and type(sub.laneLists) == "table" then
			for _, lane in ipairs(sub.laneLists) do
				if type(lane) == "table" and lane.transf == inst.transf and isShipLane(lane.transportModes) then
					lane.transportModes = copy(M.YARD.modes)
					n = n + 1
				end
			end
		end
	end
	return n
end

-- base's hook, then the yard's lanes; whatever the hook returns is passed on
local function afterHook(result, hook, berths, say)
	local function finish(...)
		if #berths == 0 then
			say("noberth", "container yard: base's large pier added no berth model we know: small ships can still use it")
		end
		for _, b in ipairs(berths) do
			local ok, n = pcall(M.setShipLanes, result.subconstructions, b.inst)
			if not ok or n == 0 then
				say("nolane", "container yard: no ship lane of its berth found after the harbour made its lanes (" ..
					tostring(ok and "none" or n) .. "): small ships can still use it")
			end
		end
		return ...
	end
	return function(...)
		return finish(hook(...))
	end
end

-- result.addModuleData[slotId] (base's callback, add) wrapped: the berth
-- model it adds is remembered for the lanes, the terminal it appends fixed
local function wrapCallback(result, add, berths, say)
	return function(transform, addModelFn, ...)
		local groups = terminalGroups(result)
		local before = groups and #groups or 0
		local fn = addModelFn
		if type(addModelFn) == "function" then
			fn = function(model, mtransf, models, ...)
				local id = addModelFn(model, mtransf, models, ...)
				if M.isBerthModel(model) then
					local into = type(models) == "table" and models or result.models
					local inst = type(into) == "table" and type(id) == "number" and into[id] or nil
					berths[#berths + 1] = { inst = inst }
				end
				return id
			end
		end
		local function finish(...)
			local ok, n = pcall(M.fixTerminals, terminalGroups(result), before)
			if not ok or n == 0 then
				say("noterminal", "container yard: no terminal of its berth found (" .. tostring(ok and "none" or n) ..
					"): it loads as a plain large pier")
			end
			return ...
		end
		return finish(add(transform, fn, ...))
	end
end

-- Hooked now, not in the callback: the callbacks run inside the hook. A
-- harbour with two yards wraps its hook twice; each wrapper runs the one
-- before it, so every yard's lanes are changed after base's.
local function extend(result, slotId, say)
	local add = type(result) == "table" and type(result.addModuleData) == "table" and result.addModuleData[slotId] or nil
	if type(add) ~= "function" then
		say("nocallback", "container yard: base's large pier left no terminal callback: it is built as a plain large pier")
		return
	end
	local berths = {}
	-- the lanes only when the table asks (M.YARD.shipLanesOnly: changing
	-- them stopped the unloading, e2e 2026-11-23); base's hook kept as is
	if M.YARD.shipLanesOnly then
		if type(result.terminateConstructionHook) == "function" then
			result.terminateConstructionHook = afterHook(result, result.terminateConstructionHook, berths, say)
		else
			say("nohook", "container yard: the harbour has no terminateConstructionHook: small ships can still use it")
		end
	end
	result.addModuleData[slotId] = wrapCallback(result, add, berths, say)
end

-- No error out of the yard's own part: it runs for every preview of the
-- harbour, and the harbour still gets base's pier when it fails.
function M.wrapUpdateFn(original, say)
	say = type(say) == "function" and say or function() end
	return function(captureParams, result, transform, tag, slotId, addModel, constrParams)
		original(captureParams, result, transform, tag, slotId, addModel, constrParams)
		local ok, err = pcall(extend, result, slotId, say)
		if not ok then say("failed", "container yard: " .. tostring(err) .. ": built as a plain large pier") end
	end
end

------------------------------------------------------------------------
-- texts (the stage 2 words as approved on 2026-11-23; the module names
-- them by the feature's string keys)
------------------------------------------------------------------------

-- {1} is the table's goods factor, filled in here (strings.json has no
-- run-time arguments for a module's description), so a playtest change of
-- the table keeps the text true
M.YARD_DESC = {
	ja = "大型船だけが着ける船着場です。商品貨物（本・衣類・工具・食料など）の積込速度が {1}倍になり（荷下ろしも同じ）、ばら積み貨物は積込速度が下がります。旅客は扱いません。",
	en = "Landing for large ships only. Goods cargo (books, clothes, tools, food and the like) loads {1} times as fast here, unloading too; bulk cargo loads more slowly. No passengers.",
}
M.STRINGS = {
	yard_name = { ja = "コンテナヤード", en = "Container Yard" },
	yard_desc = {
		ja = text.fill(M.YARD_DESC.ja, M.YARD.loadSpeedModifier),
		en = text.fill(M.YARD_DESC.en, M.YARD.loadSpeedModifier),
	},
}

return M
