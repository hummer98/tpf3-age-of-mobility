-- Strawberries (decision D-20261117-09): a new fresh raw cargo, made only
-- by one strawberry farm on the map, away from the towns that want it, so
-- the player has to work out a fast route ("a brand food industry pops up
-- away from the towns that demand it, and you scramble for a delivery
-- route"). The reward is vanilla's own: a high tier (defs.TIER) makes each
-- item worth more town experience (expPerCargoItemToTown x 2^tier), and
-- cargo_freshness treats it like every other perishable (450 s deadline).
--
-- - The cargo (content/cargos/strawberries/, vegetables' look on vehicles)
--   and the farm (content/industries/strawberry_farm/, vanilla's farm
--   copied, no placementTag so vanilla never spawns it) are plain resource
--   files: they load whether this feature is on or off. A save with either
--   in it needs the mod, hence severityRemove "Critical" (tools/generate.lua).
-- - Here: the economy entry (loadEconomy: cargoCategories.strawberries, so
--   towns can demand it and base gives experience for it), and the monthly
--   look (autoStep, D-20261117-09):
--   - from defs.START_YEAR (the first vanilla 80 km/h freight vehicle,
--     1910) the farm goes near another town, nearest first from the biggest
--     town the rules allow (defs.farmTowns), at the nearest spot at least
--     4 km from that demanding town's centre (the farthest possible on a
--     small map; vanilla's spawn spot checked by defs.check), and once it stands that town gets the demand (farm first: a
--     demand with no producer sets vanilla looking for one, see
--     afterFarm); one notice tells both. One town is looked near a month,
--     the next one out the month after (D-20261230-01: each look costs
--     0.2 to 0.4 s). What cannot be done waits for the
--     next month: no farm, no demand.
--   - a demand that breaks the rules (vanilla's own pick, or a town grown
--     into the farm's reach) is taken off again, with a log line;
--   - a farm gone (vanilla closes one without shipments) is placed again
--     elsewhere, with a notice.
--   The hand requests of the prototype (a card in the town window, shown
--   only with the developer setting, and the react events for external development tools)
--   stay for tests, behind the development test tools (dev_tests.lua).
--
-- Threads and commands as industry_closure: a request is queued and done
-- one a second, its commands sent from the update (a place request from
-- its own event when nothing waits, where the build's callback is allowed),
-- never between a build's pre and post event. Every step leaves one log
-- line with what it found.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local defs = require "hummer_age_of_mobility::/features/strawberries/defs.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local outbox = require "hummer_age_of_mobility::/features/industry_unlock/outbox.lua"

local F = {}

F.id = "strawberries"
F.name = { ja = "いちご", en = "Strawberries" }
F.description = {
	ja = "新しい生鮮の品目「いちご」（期限450秒、肉の半分）を追加します。1個あたりの町の経験値はバニラの野菜の8倍です。バニラで最高速度80km/h以上の貨物車両が初めて出る1910年（それより後に始めたゲームではすぐ）に、その時点で一番大きい町がいちごを求めるようになり、同時に産地の「いちご農園」が1つだけ拓かれます。農園は、いちごを求める町の範囲の外で、その中心から一定の距離（初期設定4km）以上離れた所のうち一番近い、ほかの町のそばに設置されます。その距離の場所が無い小さいマップでは、できるだけ遠い場所に設置されます。決まりに反する需要は外し、農園が閉鎖されたら別の場所に拓き直します。いちごは町の商業の品目の数に入るので、いちごを求める町ではバニラの商業の品目が1つ少なくなります。品目と産地はこの機能をオフにしても残ります。",
	en = "Adds a new fresh cargo, strawberries (450 s deadline, half of meat's). Each item earns eight times the town experience of vanilla's vegetables. In 1910, when vanilla's first freight vehicle of 80 km/h or more comes out (at once in a game started later), the biggest town starts asking for strawberries, and at the same time a single strawberry farm opens. It goes near another town, at the nearest spot outside the area of any town that wants strawberries and at least a set distance (4 km by default) from its centre; on a small map with no spot that far, it goes to the farthest spot there is. A demand that breaks this is taken off again, and a closed farm opens again elsewhere. Strawberries count among a town's commercial cargo types, so a town that asks for them has one fewer vanilla commercial cargo. The cargo and the farm stay when this feature is off.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "min_km",
		name = { ja = "需要する町から離す距離", en = "Distance from demanding towns" },
		tooltip = {
			ja = "いちご農園は、いちごを需要する町の中心からこの距離の内には設置されません（町の範囲の外でも）。期限が短い（450秒）ので、初期設定の4kmは、1910年の速い列車なら急げば間に合い、トラックでは1960年代まで間に合わない距離です。この距離の場所が無い小さいマップでは、できるだけ遠い場所に設置されます。すでにある農園は、設定を変えても動かしません。",
			en = "The strawberry farm is never placed within this distance of the centre of a town that demands strawberries (outside its area too). The deadline is short (450 s): at the default 4 km, a fast train of 1910 makes it if hurried, and trucks do not until the 1960s. On a small map with no spot this far, the farm goes to the farthest spot there is. A farm already standing stays where it is when this is changed.",
		},
		-- D-20261118-19: 4 km by default. 1 and 2 km are gone (a short hop
		-- a truck makes in time; small maps are handled by the farthest
		-- spot instead). Saves keep the index, so every old choice moves up:
		-- 1 -> 3 km, 2 (the old default) -> 4 km (the new default), 3 -> 5,
		-- 5 -> 6 km; a standing farm keeps its own distance (farmM), so
		-- only a farm placed later follows it.
		values = {
			{ value = 3000, ja = "3km", en = "3 km" },
			{ value = 4000, ja = "4km", en = "4 km" },
			{ value = 5000, ja = "5km", en = "5 km" },
			{ value = 6000, ja = "6km", en = "6 km" },
		},
		default = 2,
	},
	{
		key = "dev_card",
		name = { ja = "開発用：町ウィンドウのセクション", en = "Developer: town window section" },
		tooltip = {
			ja = "町ウィンドウに、いちごの需要を追加する・農園を設置するボタンを出します（試験用。ふつうはオフ）。「開発用の試験の機能」もオンのときだけ出ます。",
			en = "Shows buttons in the town window that add the strawberry demand or place the farm (for testing; normally off). Shown only while \"Development test tools\" is on as well.",
		},
		uiType = "Button",
		values = {
			{ value = false, ja = "オフ", en = "Off" },
			{ value = true, ja = "オン", en = "On" },
		},
		default = 1,
	},
}

F.strings = {
	cargo_name = { ja = "いちご", en = "Strawberries" },
	farm_name = { ja = "いちご農園", en = "Strawberry farm" },
	farm_desc = { ja = "いちごを作る農園。肥料で増産できます。", en = "A farm growing strawberries. Fertilizer boosts it." },
	card_title = { ja = "いちご（開発用）", en = "Strawberries (developer)" },
	place_button = { ja = "この町の近くにいちご農園を設置する", en = "Place the strawberry farm near this town" },
	demand_button = { ja = "この町にいちごの需要を追加する", en = "Add strawberry demand to this town" },
	has_demand = { ja = "この町はいちごを需要しています。", en = "This town demands strawberries." },
	no_demand = { ja = "この町はいちごを需要していません。", en = "This town does not demand strawberries." },
	farms = { ja = "マップのいちご農園: {1}", en = "Strawberry farms on the map: {1}" },
	notice_label = { ja = "いちご", en = "Strawberries" },
	notice_title = { ja = "いちご", en = "Strawberries" },
	notice_born = { ja = "{1}で、いちごが求められるようになりました。名産のいちご農園が{2}の近くに拓かれました。", en = "{1} now asks for strawberries. A strawberry farm has opened near {2}." },
	notice_demand = { ja = "{1}で、いちごが求められるようになりました。いちご農園は{2}の近くにあります。", en = "{1} now asks for strawberries. The strawberry farm is near {2}." },
	notice_moved = { ja = "いちご農園が閉じられ、新しい農園が{1}の近くに拓かれました。", en = "The strawberry farm has closed; a new one has opened near {1}." },
	sent = { ja = "送りました。結果はログ（[AgeOfMobility] strawberries）に出ます。", en = "Sent. The result goes to the log ([AgeOfMobility] strawberries)." },
}

-- game script events: the card's requests, the quote (GUI events reach
-- guiHandleEvent only when subscribed on the engine side), and vanilla's
-- build events (no command between a build's pre and post)
local EV_PLACE = "strawberries.place"
local EV_DEMAND = "strawberries.demand"
local EV_QUOTE = "strawberries.quote"
local PRE_BUILD = "onPreBuildProposal"
local POST_BUILD = "onPostBuildProposal"

-- vanilla's industry whose spawn spot the strawberry farm takes: the farm it is
-- copied from, so the spot fits its size
local SPOT_TAG = "farm"
local QUEUE_MAX = 8
-- real seconds a sent build may take before it counts as failed
local TIMEOUT_SECONDS = 30
-- real seconds a build's pre event may hold the work back
local BUILD_HOLD_SECONDS = 30

local function CT(name) return api.type.ComponentType[name] end

-- the setting's metres (min_km), the default's when unreadable
local DEFAULT_METRES = 4000
local function minOf(ctx)
	return tonumber(ctx.options.min_km) or DEFAULT_METRES
end

local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

------------------------------------------------------------------------
-- load time: the economy entry
------------------------------------------------------------------------

F.modifiers = {
	-- no api calls in here: data carries everything needed
	loadEconomy = function(fileName, data, ctx)
		local _, added = defs.addCategory(data)
		if not added then ctx.log.info(tostring(fileName) .. ": cargo category " .. defs.CATEGORY .. " already there, left as it is") end
		return data
	end,
}

------------------------------------------------------------------------
-- engine reads (game script and GUI)
------------------------------------------------------------------------

-- the strawberries' cargo type id: the type whose category is ours (the
-- repository's names carry whatever prefix the engine gives them). Read
-- once per Lua state; a miss is read again next time.
local cargoIdCache = nil
local function cargoId()
	if cargoIdCache then return cargoIdCache end
	local rep = api.res.cargoTypeRep
	local found = nil
	pcall(function()
		for id in pairs(rep.getAll()) do
			local c = try(function() return rep.get(id) end)
			local cat = c and try(function() return c.category end)
			if cat == defs.CATEGORY then found = tonumber(id); break end
		end
	end)
	cargoIdCache = found
	return found
end

-- the demands handed to industry_unlock that the towns do not show yet
-- (outbox.lua), laid over the needs read for the length of one game
-- script call (step); nil elsewhere. Not kept: set from the state each call
local overlayEdits = nil

-- a town's cargo needs as ids per district ({{id...}, ...}), nil when
-- unreadable. The component holds { cargo type, factor } pairs per
-- district (town_growth.script.tl reads cargoTypeAndFactor[1]).
local function rawNeedsOf(town)
	local t = engine.getComp(town, CT("TOWN"))
	if not t then return nil end
	local raw = try(function() return t.cargoNeeds end)
	if raw == nil then return nil end
	local out = {}
	for k, d in ipairs(engine.vec(raw)) do
		out[k] = {}
		for _, pair in ipairs(engine.vec(d)) do
			local id = tonumber(try(function() return pair[1] end))
			if id then out[k][#out[k] + 1] = id end
		end
	end
	return out
end

-- the needs as this call sees them: with a handed-over demand laid over
local function needsOf(town)
	local out = rawNeedsOf(town)
	local e = out and overlayEdits and overlayEdits[tostring(town)]
	if e then return outbox.overlay(out, e) end
	return out
end

-- A town's needs sent: by its own command, or, while industry_unlock is
-- on, handed to that feature's one command a town and month (outbox.lua;
-- the command replaces all of a town's needs, two in a month lose one).
-- cargo, add: the change itself (strawberries added or taken off).
local function sendNeeds(ctx, s, town, needs, cargo, add)
	if outbox.routed(ctx) then
		outbox.record(s, town, cargo, add)
		overlayEdits = s.needsEdits
		return true
	end
	return pcall(function()
		api.cmd.sendCommand(api.cmd.makeTownUpdateCargoNeedsCmd(town, needs, true))
	end)
end

local function demands(town, id)
	local needs = needsOf(town)
	if not needs or not id then return false end
	local _, added = defs.needsWith(needs, id)
	return not added
end

local function isTown(town)
	town = tonumber(town)
	return town ~= nil and engine.exists(town) and engine.getComp(town, CT("TOWN")) ~= nil
end

-- the middle of an entity's bounding box (base entity_util.getPosition,
-- which base uses for towns too), nil when unreadable
local function posOf(e)
	local ok, x, y = pcall(function()
		local bb = api.engine.getComponent(e, CT("BOUNDING_VOLUME")).bbox
		return (bb.min.x + bb.max.x) / 2, (bb.min.y + bb.max.y) / 2
	end)
	if ok and tonumber(x) and tonumber(y) then return tonumber(x), tonumber(y) end
	return nil
end

-- the town whose area a point is in, as the engine has it (base's
-- celebrations use getClosestTown the same way); nil when it cannot say
local function closestTown(x, y)
	local t = try(function()
		local p = api.type.Vec3f.new(x, y, 0)
		return api.engine.util.town.getClosestTown(p)
	end)
	t = tonumber(t)
	if t and t >= 0 then return t end
	return nil
end

-- every town { id, x, y } (sorted by id) and the towns that demand
-- strawberries ({ [id] = true }: read from the towns' needs, so the
-- demands AoM added and any vanilla added count alike)
local function townsAndDemand(id)
	local towns, demand = {}, {}
	local ids = engine.entitiesWith(CT("TOWN"))
	table.sort(ids)
	for _, t in ipairs(ids) do
		local x, y = posOf(t)
		towns[#towns + 1] = { id = t, x = x, y = y }
		if id and demands(t, id) then demand[t] = true end
	end
	return towns, demand
end

-- the strawberry farms on the map: industry ids, sorted
local function farms()
	local out = {}
	for _, e in ipairs(engine.entitiesWith(CT("INDUSTRY"))) do
		local ind = engine.getComp(e, CT("INDUSTRY"))
		local c = ind and try(function() return ind.construction end)
		local con = c and engine.getComp(c, CT("CONSTRUCTION"))
		local fileName = con and try(function() return con.fileName end)
		if defs.isFarm(fileName) then out[#out + 1] = e end
	end
	table.sort(out)
	return out
end

local function positionOf(industry)
	local ok, x, y = pcall(function()
		local ind = api.engine.getComponent(industry, CT("INDUSTRY"))
		local con = api.engine.getComponent(ind.construction, CT("CONSTRUCTION"))
		local t = con.transf
		return tonumber(t[13]), tonumber(t[14])
	end)
	if ok and x and y then return x, y end
	return nil
end

-- the farms where they stand: { id, x, y, cell, keep } (cell: the engine's
-- town area of the spot when it answers; keep: the distance the farm AoM
-- knows was placed with, a.farmM, see defs.keepFor). a: the monthly
-- look's record (s.auto), may be nil.
local function farmSpots(a)
	local out = {}
	for _, f in ipairs(farms()) do
		local x, y = positionOf(f)
		local keep = type(a) == "table" and a.farm == f and tonumber(a.farmM) or nil
		out[#out + 1] = { id = f, x = x, y = y, cell = x and closestTown(x, y), keep = keep }
	end
	return out
end

-- a plain copy of a params table (the proposal's may be engine data);
-- nil when it cannot be walked
local function copyPlain(v, depth)
	depth = depth or 0
	if type(v) ~= "table" or depth > 8 then return v end
	local out = {}
	local ok = pcall(function()
		for k, x in pairs(v) do out[k] = copyPlain(x, depth + 1) end
	end)
	return ok and out or nil
end

------------------------------------------------------------------------
-- game script: the requests
------------------------------------------------------------------------

local function same(a, b)
	return type(a) == "table" and type(b) == "table" and a.k == b.k and tonumber(a.e) == tonumber(b.e)
end

local function enqueue(ctx, req)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	local q = type(s.queue) == "table" and s.queue or {}
	if same(s.busy, req) then return end
	for _, r in ipairs(q) do
		if same(r, req) then return end
	end
	if #q >= QUEUE_MAX then
		ctx.log.warn("request dropped, " .. #q .. " waiting already: " .. req.k .. " " .. tostring(req.e))
		return
	end
	q[#q + 1] = req
	s.queue = q
	ctx.state:set(s)
end

local function startDemand(ctx, s, req)
	local town = req.e
	if not isTown(town) then
		ctx.log.info("demand: " .. tostring(town) .. " is not a town")
		return
	end
	local id = cargoId()
	if not id then
		ctx.log.warn("demand for " .. engine.nameOf(town) .. ": the strawberries cargo type was not found (cargo file not loaded?)")
		return
	end
	local needs = needsOf(town)
	if not needs then
		ctx.log.warn("demand for " .. engine.nameOf(town) .. ": the town's cargo needs could not be read")
		return
	end
	-- the placement rules seen from the town: no farm in its area nor
	-- within min_km of its centre
	local minM = minOf(ctx)
	local tx, ty = posOf(town)
	local spots = farmSpots(s.auto)
	local towns = townsAndDemand(nil)
	local fine, why, farm = defs.demandAllowed({ id = town, x = tx, y = ty }, towns, spots, minM)
	if not fine then
		ctx.log.info(string.format("demand for %s (town %s): refused (%s: farm %s), keep %.0f m", engine.nameOf(town), tostring(town), tostring(why), tostring(farm), minM))
		return
	end
	local new, added = defs.needsWith(needs, id)
	if not added then
		ctx.log.info(string.format("demand: %s (town %s) already demands strawberries (cargo %d)", engine.nameOf(town), tostring(town), id))
		return
	end
	local ok, err = sendNeeds(ctx, s, town, new, id, true)
	if not ok then
		ctx.log.warn("demand for " .. engine.nameOf(town) .. ": command not sent: " .. tostring(err))
		return
	end
	-- checked on the next look: whether the town took it
	s.busy = { k = "demand", e = town, id = id, at = os.time() }
	ctx.log.info(string.format("demand: strawberries (cargo %d) added to %s (town %s), commercial %d -> %d types",
		id, engine.nameOf(town), tostring(town), #(needs[defs.COMMERCIAL_SLOT] or {}), #new[defs.COMMERCIAL_SLOT]))
end

local function checkDemand(ctx, s, b, now)
	if demands(b.e, b.id) then
		ctx.log.info(string.format("demand: %s (town %s) now demands strawberries", engine.nameOf(b.e), tostring(b.e)))
	elseif now - (tonumber(b.at) or now) < TIMEOUT_SECONDS then
		return
	else
		ctx.log.warn(string.format("demand: %s (town %s) still does not demand strawberries after %d s", engine.nameOf(b.e), tostring(b.e), TIMEOUT_SECONDS))
	end
	s.busy = nil
end

-- the notification (notice.res.lua / notice.script.lua); the log line is
-- the fallback when it cannot be sent
local NOTICE_TYPE = "hummer_age_of_mobility::/features/strawberries/notice.script"
-- game ms a notice stays in the popup area (base's default)
local NOTICE_SHOW_MS = 60000

-- params.param = the kind (born / moved / demand): UI Overhaul's
-- notification ridge groups by type + param, so the kinds get an icon each
-- (vanilla only hands params back to notice.script)
local function notify(ctx, params)
	params.param = params.kind
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
			type = NOTICE_TYPE, params = params, autoDismissDuration = NOTICE_SHOW_MS,
		}))
	end)
	ctx.log.info(string.format("notice %s: demand %s, farm near %s%s", tostring(params.kind), tostring(params.demand),
		tostring(params.near), ok and "" or (" - not sent: " .. tostring(err))))
	return ok
end

-- How the farm is built (a request's "mode", for finding out in game
-- what the engine accepts; the default is the first that worked):
-- simple: a SimpleProposal with the farm's file, the spawn's transf and
--   params, errors not ignored (vanilla's prospection does not ignore them)
-- simple_ignore: the same with ignoreErrors
-- vanilla: vanilla's spawn proposal as it is (a vanilla farm: the control,
--   whether the spot and the command work at all)
-- (no "swap" of the file name in vanilla's proposal: an element of an
-- engine list does not keep what is written into it, and its construction
-- is already evaluated as a farm)
local MODES = { simple = true, simple_ignore = true, vanilla = true }
local DEFAULT_MODE = "simple"

-- One line on what the engine did with a build (the command's callback:
-- res is WorldBuildProposalCommandData, cmd.d.tl). Read field by field: a
-- missing one must not lose the rest. Only logs (no state: the callback
-- may run where the feature's state is not at hand).
-- entities: the callback's third argument (cmd.d.tl), when the data has none
local function logResult(ctx, label, res, success, entities)
	local function list(v)
		local out = {}
		for _, m in ipairs(engine.vec(v)) do out[#out + 1] = tostring(m) end
		return #out > 0 and table.concat(out, " | ") or "-"
	end
	local data = try(function() return res.resultProposalData end)
	local es = data and try(function() return data.errorState end)
	local col = data and try(function() return data.collisionInfo.collisionEntities end)
	local ents = try(function() return res.resultEntities end) or entities
	local line = string.format("place: build %s (%s): entities %d, critical %s, errors %s, warnings %s, collisions %d, cost %s",
		success and "done" or "REFUSED", label, #engine.vec(ents),
		tostring(es and try(function() return es.critical end)),
		es and list(try(function() return es.messages end)) or "-",
		es and list(try(function() return es.warnings end)) or "-",
		#engine.vec(col), tostring(data and try(function() return data.costs end)))
	pcall(function()
		if success then ctx.log.info(line) else ctx.log.warn(line) end
	end)
end
-- the strawberry farm as a construction of its own at the spot vanilla picked for
-- a farm near the town: the spawn proposal's transf and params (a farm's,
-- the same params the strawberry farm takes), built as a SimpleProposal with the
-- strawberry farm's file, when the placement rules allow the spot
-- (defs.check: one farm on the map, not in a demanding town's area nor
-- within min_km of its centre). farmCount: farms on the map now. Returns
-- true and the spot, or nil, why and the rule's code (defs.check's, or
-- "no_spawn" when vanilla gave no spot).
-- adjust: { add = {[town]=true}, remove = {[town]=true} }, demands sent in
-- this look that the towns' needs do not show yet. withCallback: only from
-- an event (the update refuses callbacks: the command is then sent without
-- one from the start, never twice).
-- Split in two (proposeFarm: vanilla's spot and the rules; sendFarm: the
-- build) so a small map's look can compare spots before building one.
-- minM: the distance to keep; 0 for the farthest spot of a small map,
-- where only the area rule holds. The proposal carries .away, the spot's
-- distance to the nearest demanding town outside its area.
local function proposeFarm(ctx, town, farmCount, adjust, minM)
	if farmCount >= defs.MAX_FARMS then return nil, "refused (one_only): a strawberry farm is on the map already", "one_only" end
	local p = try(function() return api.engine.util.proposal.makeIndustrySpawnProposal(SPOT_TAG, town) end)
	if not p then return nil, "vanilla found no spot for a " .. SPOT_TAG, "no_spawn" end
	-- a Proposal (type.d.tl): its constructions are toAdd (toAdd_native
	-- the same as a vector); constructionsToAdd is SimpleProposal's
	local c = try(function() return p.toAdd[1] end) or try(function() return p.toAdd_native[1] end)
		or try(function() return p.constructionsToAdd[1] end)
	if not c then return nil, "the spawn proposal has no construction", "no_spawn" end
	local transf = try(function() return c.transf end)
	if transf == nil then return nil, "the spawn proposal's position could not be read", "no_spawn" end
	local x, y = tonumber(try(function() return transf[13] end)), tonumber(try(function() return transf[14] end))
	local towns, demand = townsAndDemand(cargoId())
	-- a demand just sent this look is not in the towns' needs yet
	adjust = adjust or {}
	for t in pairs(adjust.add or {}) do demand[t] = true end
	for t in pairs(adjust.remove or {}) do demand[t] = nil end
	local cell = x and closestTown(x, y)
	local allowed, why, near = defs.check({ x = x, y = y }, towns, demand, farmCount, minM, cell)
	if not allowed then
		local n = 0
		for _ in pairs(demand) do n = n + 1 end
		return nil, string.format("refused (%s%s) the spot %s, %d demanding town(s), keep %.0f m", tostring(why),
			near and (": " .. engine.nameOf(near) .. " " .. tostring(near)) or "", x and string.format("x %.0f y %.0f", x, y) or "unknown", n, minM), why
	end
	return { p = p, c = c, transf = transf, x = x, y = y, away = defs.nearestDemand({ x = x, y = y }, towns, demand, cell) }
end

local function sendFarm(ctx, town, prop, mode, withCallback)
	local p, c, transf, x, y = prop.p, prop.c, prop.transf, prop.x, prop.y
	local params = copyPlain(try(function() return c.construction.params end))
	local keys = {}
	if type(params) == "table" then
		for k in pairs(params) do keys[#keys + 1] = tostring(k) end
		table.sort(keys)
	else
		params = {}
	end
	if params.seed == nil then params.seed = math.random(1, 1000000000) end
	mode = MODES[mode] and mode or DEFAULT_MODE
	local label = string.format("%s near %s (town %s) at %s", mode, engine.nameOf(town), tostring(town),
		x and string.format("x %.0f y %.0f", x, y) or "unknown position")
	local ok, err = pcall(function()
		local cmd
		if mode == "vanilla" then
			-- vanilla's own proposal, as its prospection sends it
			cmd = api.cmd.makeWorldBuildProposalCmd(p, nil, false, false)
		else
			local sp = api.type.SimpleProposal.new()
			local ce = api.type.SimpleProposal.ConstructionEntity.new()
			ce.fileName = defs.FARM_FILE
			ce.params = params
			ce.transf = transf
			ce.playerEntity = -1
			-- the farm's plots: the spawn params carry them when vanilla made
			-- them; without, the slots are filled as a new farm's
			ce.autoFillSlots = params.modules == nil
			-- the whole list at once: an element written into the engine's
			-- list is lost (in game 2026-11-16: "build done", 0 entities;
			-- mod.io 6415619 Pay Your Tolls assigns { ce } the same way)
			sp.constructionsToAdd = { ce }
			cmd = api.cmd.makeWorldBuildProposalCmd(sp, nil, mode == "simple_ignore", false)
		end
		-- a callback is refused in the update ("Callbacks are currently
		-- disallowed", in game 2026-11-16) and allowed in an event (base's
		-- loan script); the place request runs from its event (handleEvent)
		-- so the answer can be logged, and without one where it cannot
		if not withCallback then
			api.cmd.sendCommand(cmd)
			label = label .. ", from the update without a callback: the result only as a new farm or none"
		else
			local okCb, errCb = pcall(function()
				-- the whole callback guarded: it may run in another worker
				api.cmd.sendCommand(cmd, function(res, success, entities)
					pcall(logResult, ctx, label, res, success, entities)
				end)
			end)
			if not okCb then
				if not tostring(errCb):find("allback", 1, true) then error(errCb, 0) end
				api.cmd.sendCommand(cmd)
				label = label .. ", no callback here: the result only as a new farm or none"
			end
		end
	end)
	if not ok then return nil, "build not sent: " .. tostring(err) end
	ctx.log.info(string.format("place: farm sent (%s), params from the %s spawn: %s", label, SPOT_TAG,
		#keys > 0 and table.concat(keys, ",") or "none (seed only)"))
	return true, x, y
end

local function buildFarm(ctx, town, farmCount, mode, adjust, withCallback)
	local prop, why, code = proposeFarm(ctx, town, farmCount, adjust, minOf(ctx))
	if not prop then return nil, why, code end
	return sendFarm(ctx, town, prop, mode, withCallback)
end

local function startPlace(ctx, s, req, fromEvent)
	local town = req.e
	if not isTown(town) then
		ctx.log.info("place: " .. tostring(town) .. " is not a town")
		return
	end
	local before = farms()
	local ok, x, y = buildFarm(ctx, town, #before, req.mode, nil, fromEvent)
	if not ok then
		ctx.log.info(string.format("place near %s (town %s): %s", engine.nameOf(town), tostring(town), tostring(x)))
		return
	end
	s.busy = { k = "place", e = town, before = before, at = os.time(), x = x, y = y }
end

-- set below (they need the monthly look's helpers)
local afterFarm

local function checkPlace(ctx, s, b, now)
	local known = {}
	for _, id in ipairs(type(b.before) == "table" and b.before or {}) do known[id] = true end
	local new = nil
	local all = farms()
	for _, id in ipairs(all) do
		if not known[id] then new = id; break end
	end
	if not new then
		if now - (tonumber(b.at) or now) < TIMEOUT_SECONDS then return end
		ctx.log.warn(string.format("place near %s (town %s): no new farm after %d s (build refused?)", engine.nameOf(b.e), tostring(b.e), TIMEOUT_SECONDS))
		s.busy = nil
		return
	end
	local x, y = positionOf(new)
	ctx.log.info(string.format("place: farm built near %s (town %s): industry %s at %s, farms now %d",
		engine.nameOf(b.e), tostring(b.e), tostring(new), x and string.format("x %.0f y %.0f", x, y) or "unknown position", #all))
	s.busy = nil
	-- a farm stands, by whatever hand: looking for the next one, should
	-- this one close, starts from the nearest town
	if type(s.auto) == "table" then s.auto.look = nil end
	if b.auto then
		s.auto = type(s.auto) == "table" and s.auto or {}
		local a = s.auto
		a.farm, a.near = new, b.e
		-- the distance it was placed with: the setting, or less on a small
		-- map (its farthest spot); the farm keeps to that while it stands
		local towns, demand = townsAndDemand(cargoId())
		local wants = defs.pairOf({ pending = b.pending, town = a.town }, demand)
		a.farmM = x and defs.keepFor({ x = x, y = y }, towns, wants, minOf(ctx), closestTown(x, y)) or nil
		local moved = b.notice == "moved"
		if moved then
			notify(ctx, { kind = "moved", near = engine.nameOf(b.e) })
		end
		-- the demand now that the farm stands, and the first notice; every
		-- farm where the engine has it (its town area), the new one first
		local spots = farmSpots(a)
		for i, sp in ipairs(spots) do
			if sp.id == new and i > 1 then table.remove(spots, i); table.insert(spots, 1, sp); break end
		end
		afterFarm(ctx, s, spots, nil, nil, minOf(ctx), b.pending, moved)
	end
end

------------------------------------------------------------------------
-- game script: the monthly look (D-20261117-09)
------------------------------------------------------------------------

-- towns the farthest spot is chosen from (one spawn proposal each, all in
-- one update: once built it is over)
local FARM_TRIES = 3

local function year()
	local y = try(function() return api.engine.util.getYear() end)
	return tonumber(y)
end

-- the game month (as the other features count it), nil when unreadable
local function monthOf(now)
	local y = tonumber(try(function() return api.util.getDefaultYearDuration() end))
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

-- people capacity per town (residential + commercial + industrial,
-- townBuildingSystem.getTown2personCapacitiesMap): the town's size
local function townSizes()
	local out = {}
	pcall(function()
		for town, caps in pairs(api.engine.system.townBuildingSystem.getTown2personCapacitiesMap()) do
			local n = 0
			for _, c in ipairs(engine.vec(caps)) do n = n + (tonumber(c) or 0) end
			out[tonumber(town) or town] = n
		end
	end)
	return out
end

-- Once a game month, with nothing else in progress: from START_YEAR on,
-- rule-breaking demands off, a demand for the biggest town allowed when
-- no town has one, the farm when there is none (near another town, at the
-- nearest spot 4 km or more from the demanding town's centre, else the
-- farthest).
-- the town a farm stands near, for the notices: the one AoM placed it
-- near when it is AoM's farm, else the town of its spot (a.near would be
-- an older farm's)
local function farmTown(a, f, towns)
	if f == nil then return nil end
	return (a.farm == f.id and a.near) or f.cell or (f.x and (defs.cellOf(f, towns) or {}).id) or a.near
end

-- The farm the record (a.farm, a.farmM) is about, brought up to date
-- before the rules are checked: a farm AoM did not see standing up (an
-- older save's, placed by hand, or seen only after the 30 s wait) is taken
-- in, with the distance it stands at now when that is less than the
-- setting (defs.keepFor; measured to the town it is paired with, or the
-- town chosen for the demand while the farm waits for it, defs.pairOf).
-- Why before the check:
-- an older save's farm placed with 2 km would otherwise break the 4 km
-- rule at once and lose its demand (D-20261118-19: standing farms stay as
-- they are). spots get their .keep. Returns true when the record changed.
local function remember(ctx, a, spots, towns, demand, minM)
	local f = nil
	for _, sp in ipairs(spots) do if sp.id == a.farm then f = sp end end
	local changed = false
	if f == nil then
		f = spots[1]
		if f == nil then return false end
		a.farm, a.near, a.farmM = f.id, farmTown({}, f, towns), nil
		changed = true
	end
	if tonumber(a.farmM) == nil and f.x then
		a.farmM = defs.keepFor(f, towns, defs.pairOf(a, demand), minM, f.cell)
		changed = true
		if a.farmM < minM then
			ctx.log.info(string.format("monthly look: farm %s keeps %.0f m from the demanding towns (where it stands; the setting is %.0f m)",
				tostring(f.id), a.farmM, minM))
		end
	end
	f.keep = tonumber(a.farmM)
	return changed
end

-- whether the first notice has gone ("born"); saves from the prototype
-- recorded farmEver instead
local function announced(a)
	return a.announced == true or a.farmEver == true
end

-- the demand for town, sent; true when sent
local function addDemand(ctx, s, id, town, why)
	local new, added = defs.needsWith(needsOf(town), id)
	if not added then return true end
	if not sendNeeds(ctx, s, town, new, id, true) then return false end
	ctx.log.info(string.format("demand: strawberries (cargo %d) added to %s (town %s), %s",
		id, engine.nameOf(town), tostring(town), why))
	return true
end

-- The farm first, the demand after it stands (the coordinator's call,
-- after the 1910 test game): a demand with no producer on the map makes
-- vanilla look for one ("Attempting to spawn new industry due to new
-- cargo demands" / "Required industries not found for cargo strawberries"
-- every few seconds); with the farm already there it never looks. One
-- notice still tells both ("born"), so for the player they come together.
-- Called when an AoM farm is seen standing (checkPlace) and by the
-- monthly look when a farm stands and no town demands (a farm seen only
-- after the 30 s wait, or a demand send that failed).
-- spots: every farm standing (farmSpots; the rules hold for each), the
-- first named in the notices. quiet: no notice for a demand given here
-- (the caller has told the farm's own news already).
afterFarm = function(ctx, s, spots, towns, demand, minM, pending, quiet)
	local a = s.auto
	local id = cargoId()
	if not id or type(spots) ~= "table" or spots[1] == nil then return end
	local f = spots[1]
	towns = towns or select(1, townsAndDemand(id))
	if demand == nil then
		local _
		_, demand = townsAndDemand(id)
	end
	-- a farm AoM did not see standing up (placed by hand, or seen only
	-- after the 30 s wait): recorded, so a later closure places the next one
	-- away from it
	local known = false
	for _, sp in ipairs(spots) do if sp.id == a.farm then known = true end end
	if not known then a.farm, a.near = f.id, farmTown({}, f, towns) end
	local near = farmTown(a, f, towns)
	if next(demand) == nil then
		-- the town chosen with the farm, when the rules still allow it with
		-- the farm where it stands; else the biggest allowed now
		local pick = nil
		if pending ~= nil then
			for _, t in ipairs(towns) do
				if t.id == pending and defs.demandAllowed(t, towns, spots, minM) then pick = t end
			end
		end
		if pick == nil then
			local sizes = townSizes()
			for _, t in ipairs(towns) do t.size = sizes[t.id] or 0 end
			pick = defs.pickDemandTown(towns, spots, minM)
		end
		if pick == nil then
			ctx.log.info("monthly look: the farm stands, but no town may take the demand now (the farm's rules), next month again")
			return
		end
		if not addDemand(ctx, s, id, pick.id, string.format("the farm standing near %s", near and engine.nameOf(near) or "?")) then return end
		a.town, a.pending = pick.id, nil
		if announced(a) then
			if quiet then return end
			-- the demand moved to another town while the farm stands
			-- (D-20261117-21)
			notify(ctx, { kind = "demand", demand = engine.nameOf(pick.id), near = near and engine.nameOf(near) or "?" })
			return
		end
	elseif a.town == nil or not demand[a.town] then
		-- a demand made by hand or by vanilla, within the rules: the notice
		-- names it
		for _, t in ipairs(towns) do
			if demand[t.id] then a.town = t.id; break end
		end
		a.pending = nil
	else
		a.pending = nil
	end
	if not announced(a) then
		a.announced = true
		notify(ctx, { kind = "born", demand = a.town and engine.nameOf(a.town) or "?", near = near and engine.nameOf(near) or "?" })
	end
end

-- placed again: elsewhere than the town the closed farm stood near (that
-- one only when no other town is left); list is changed and returned
local function notLastTown(list, a, kind)
	if kind == "moved" and a.near ~= nil and #list > 1 then
		for i = #list, 1, -1 do
			if list[i].id == a.near then table.remove(list, i) end
		end
	end
	return list
end

-- monthly looks at least (one town each, every town past min_km once)
-- before the farthest spot is taken: vanilla's spot near a town is picked
-- anew each time, and one unlucky month must not put the farm out of reach
local SHORT_MONTHS = 3

-- the round of looks in progress (a.look) when it is about these demanding
-- towns (wants, { [id] = true }) and this distance, else nil: what was
-- refused under others says nothing about these
local function roundFor(a, wants, minM)
	local look = a.look
	if type(look) ~= "table" or look.m ~= minM or type(look.wants) ~= "table" then return nil end
	local n = 0
	for _ in pairs(wants) do n = n + 1 end
	if n ~= #look.wants then return nil end
	for _, t in ipairs(look.wants) do
		if not wants[t] then return nil end
	end
	return look
end

-- The small map's farm (autoStep): vanilla's spots near the towns
-- farthest from the demanding towns (FARM_TRIES of them; the town the
-- closed farm stood near last unless it is the only one), with the area
-- rule only, and the one farthest from a demanding town built. checkPlace
-- records its real distance (a.farmM), so the farm and its demand keep to
-- it. True when the build was sent (s.busy set).
local function placeFarthest(ctx, s, a, towns, wants, adjust, kind, minM)
	local list = notLastTown(defs.fallbackTowns(towns, wants), a, kind)
	local before = farms()
	local cands = {}
	for i, t in ipairs(list) do
		if i > FARM_TRIES then break end
		local prop, why = proposeFarm(ctx, t.id, #before, adjust, 0)
		if prop then
			prop.town = t.id
			cands[#cands + 1] = prop
		else
			ctx.log.info(string.format("monthly look: farthest spot near %s (town %s): %s", engine.nameOf(t.id), tostring(t.id), tostring(why)))
		end
	end
	local best = defs.farthest(cands, minM)
	if not best then return false end
	ctx.log.info(string.format("monthly look: no spot %.0f m from a demanding town; the farthest of %d spot(s): near %s (town %s), %.0f m",
		minM, #cands, engine.nameOf(best.town), tostring(best.town), best.away))
	local ok, x, yy = sendFarm(ctx, best.town, best, DEFAULT_MODE, false)
	if not ok then
		ctx.log.info(string.format("monthly look: farm near %s (town %s): %s", engine.nameOf(best.town), tostring(best.town), tostring(x)))
		return false
	end
	s.busy = { k = "place", e = best.town, before = before, at = os.time(), x = x, y = yy, auto = true, notice = kind, pending = a.pending }
	return true
end

-- Once a game month, with nothing else in progress: from START_YEAR on,
-- rule-breaking demands off; with no farm, the farm placed (near the next
-- town out from the town that has or will get the demand); with a farm and
-- no demand, the demand given (afterFarm). Nothing that cannot be done
-- this month is half done: no farm, no demand.
local function autoStep(ctx, s)
	local y = year()
	if not y or y < defs.START_YEAR then return end
	local id = cargoId()
	if not id then
		ctx.log.warn("monthly look: the strawberry cargo type was not found")
		return
	end
	s.auto = type(s.auto) == "table" and s.auto or {}
	local a = s.auto
	-- older saves' count of months with only spots short of min_km
	a.short = nil
	local minM = minOf(ctx)
	local towns, demand = townsAndDemand(id)
	local sizes = townSizes()
	for _, t in ipairs(towns) do t.size = sizes[t.id] or 0 end
	local spots = farmSpots(a)
	remember(ctx, a, spots, towns, demand, minM)
	-- demands against the rules: vanilla's own pick (tier 3 is a last
	-- resort there), or a town that grew towards the farm
	local taken = {}
	for _, t in ipairs(towns) do
		if demand[t.id] then
			local ok, why, farm = defs.demandAllowed(t, towns, spots, minM)
			if not ok then
				local new, removed = defs.needsWithout(needsOf(t.id), id)
				if removed and sendNeeds(ctx, s, t.id, new, id, false) then
					demand[t.id], taken[t.id] = nil, true
					if a.town == t.id then a.town = nil end
					ctx.log.info(string.format("demand taken off %s (town %s): %s (farm %s, keep %.0f m)",
						engine.nameOf(t.id), tostring(t.id), tostring(why), tostring(farm), minM))
				end
			end
		end
	end
	if #spots > 0 then
		a.look = nil
		afterFarm(ctx, s, spots, towns, demand, minM, a.pending)
		return
	end
	-- no farm: placed first. The town to give the demand is chosen now and
	-- counts in the spot's rules, but gets the demand only once the farm
	-- stands (checkPlace -> afterFarm). A town that demands already (the
	-- farm closed, or vanilla's own pick) keeps it.
	local plan = {}
	if next(demand) == nil then
		-- the town chosen when the round began stays (while it is on the
		-- map): two towns changing places as the biggest would start the
		-- round again each time, and no farm would come
		local pick, kept = nil, false
		if a.pending ~= nil and roundFor(a, { [a.pending] = true }, minM) then
			for _, t in ipairs(towns) do
				if t.id == a.pending then pick, kept = t, true end
			end
		end
		pick = pick or defs.pickDemandTown(towns, spots, minM)
		if not pick then
			ctx.log.info("monthly look: no town may take the demand now (the farm's rules), next month again")
			return
		end
		a.pending = pick.id
		plan[pick.id] = true
		if not kept then
			ctx.log.info(string.format("monthly look: %s (town %s) chosen for the demand (the biggest allowed, size %d), year %d; the farm first",
				engine.nameOf(pick.id), tostring(pick.id), tonumber(pick.size) or 0, y))
		end
	end
	local wants = {}
	for t in pairs(demand) do wants[t] = true end
	for t in pairs(plan) do wants[t] = true end
	local kind = announced(a) and "moved" or "born"
	local list = notLastTown(defs.farmTowns(towns, wants, minM), a, kind)
	local adjust = { add = plan, remove = taken }
	local look = roundFor(a, wants, minM)
	if look == nil then
		look = { wants = {}, m = minM, tried = {} }
		for t in pairs(wants) do look.wants[#look.wants + 1] = t end
		table.sort(look.wants)
	end
	local t = defs.nextFarmTown(list, look.tried, SHORT_MONTHS)
	if t then
		-- recorded before the build is sent: a farm that never stands up
		-- is a look at this town too, the next month goes on
		look.tried[#look.tried + 1] = t.id
		a.look = look
		local before = farms()
		local ok, x, yy = buildFarm(ctx, t.id, #before, DEFAULT_MODE, adjust)
		if ok then
			s.busy = { k = "place", e = t.id, before = before, at = os.time(), x = x, y = yy, auto = true, notice = kind, pending = a.pending }
			return
		end
		ctx.log.info(string.format("monthly look: farm near %s (town %s): %s", engine.nameOf(t.id), tostring(t.id), tostring(x)))
	end
	-- no spot min_km away ("on a very small map it cannot be helped",
	-- D-20261118-19): no town that far, or every one of them looked near
	-- (SHORT_MONTHS looks at least) in the months before. Then the farthest
	-- spot there is, outside the demanding towns' areas (a spot past min_km
	-- first, when one comes up); else no farm would ever come, and no
	-- demand either. Whatever comes of it, the round is over: with no farm
	-- next month starts from the nearest town.
	if not t then
		a.look = nil
		if placeFarthest(ctx, s, a, towns, wants, adjust, kind, minM) then return end
	end
	-- why nothing was tried: every other town's distance to the nearest
	-- demanding town (a small map may have none past min_km)
	local why = ""
	if #list == 0 then
		local d = {}
		for _, t in ipairs(defs.spotTowns(towns, wants)) do
			d[#d + 1] = string.format("%s %s", engine.nameOf(t.id), t.away == math.huge and "no position" or string.format("%.0f m", t.away))
		end
		why = string.format(" (no town at least %.0f m from a demanding town: %s)", minM, #d > 0 and table.concat(d, ", ") or "no other town")
	end
	ctx.log.info("monthly look: no spot for the farm this month, no demand either, next month again" .. why)
end

-- per worker, only to skip work: one look at the state a second
local lastLook = nil

local stepBody

-- fromEvent: called from an event, at once (the once-a-second limit is
-- the update's)
local function step(ctx, fromEvent)
	local now = os.time()
	if lastLook == now and not fromEvent then return end
	lastLook = now
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	-- the demands handed to industry_unlock: dropped once the towns show
	-- them (or when it is off again: then this feature sends its own), the
	-- rest laid over the needs read in this call
	local cleared = false
	if outbox.routed(ctx) then
		cleared = outbox.clearTaken(s, rawNeedsOf)
		overlayEdits = s.needsEdits
	elseif s.needsEdits ~= nil then
		s.needsEdits, cleared = nil, true
	end
	local ok, err = pcall(stepBody, ctx, fromEvent, now, s)
	overlayEdits = nil
	if cleared then ctx.state:set(s) end
	if not ok then error(err, 0) end
end

stepBody = function(ctx, fromEvent, now, s)
	local q = type(s.queue) == "table" and s.queue or {}
	if not s.busy and #q == 0 then
		-- the monthly look, when nothing else is in progress (and never from
		-- an event: the update's job)
		if fromEvent then return end
		local m = monthOf(engine.gameTime())
		if m == nil or m == s.autoMonth or s.inBuild then return end
		s.autoMonth = m
		autoStep(ctx, s)
		ctx.state:set(s)
		return
	end
	if s.inBuild then
		local since = tonumber(s.inBuild)
		if since and now >= since and now - since < BUILD_HOLD_SECONDS then return end
		s.inBuild = nil
	end
	if s.busy then
		-- an event does not wait: its request stays queued for the update
		if fromEvent then return end
		local b = s.busy
		if b.k == "place" then checkPlace(ctx, s, b, now) else checkDemand(ctx, s, b, now) end
	else
		local req = table.remove(q, 1)
		s.queue = #q > 0 and q or nil
		if req.k == "place" then startPlace(ctx, s, req, fromEvent) else startDemand(ctx, s, req) end
	end
	ctx.state:set(s)
end

local function markBuild(ctx, name)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if name == PRE_BUILD then
		-- nothing to send: the player's builds cost no state write; from
		-- START_YEAR the monthly look may send at any update, so recorded
		if not s.busy and not (type(s.queue) == "table" and #s.queue > 0) and (year() or 0) < defs.START_YEAR then return end
		s.inBuild = os.time()
	else
		if not s.inBuild then return end
		s.inBuild = nil
	end
	ctx.state:set(s)
end

F.gameScript = {
	events = { EV_PLACE, EV_DEMAND, EV_QUOTE, PRE_BUILD, POST_BUILD },
	-- queue: requests waiting ({ k = "place" | "demand", e = town }); busy:
	-- the one sent, waiting for its result (auto, notice: the monthly
	-- look's farm and the notice to send when it stands); inBuild: os.time
	-- of a build's pre event without its post yet; autoMonth: the game
	-- month of the last monthly look; auto: { town (the demand the notice
	-- names), pending (the town chosen for the demand, given once the farm
	-- stands), farm, near, announced (the first notice went: a farm placed
	-- after it is "moved"; farmEver in saves of the prototype), farmM (the
	-- distance the standing farm keeps, D-20261118-19; absent in older
	-- saves: taken in at the first look), look (the round of monthly looks
	-- while there is no farm: { wants (the demanding towns' ids it is
	-- about), m (the distance kept, metres), tried (the towns looked near,
	-- one id a month) }; older saves have short instead, dropped) }
	stateVersion = 1,
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		step(ctx)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == PRE_BUILD or name == POST_BUILD then
			markBuild(ctx, name)
		elseif (name == EV_PLACE or name == EV_DEMAND) and not devTests.on(ctx) then
			-- hand requests (the card, outside tools): tests only
			devTests.refuse(name)
		elseif (name == EV_PLACE or name == EV_DEMAND) and type(param) == "table" and tonumber(param.town) then
			enqueue(ctx, { k = name == EV_PLACE and "place" or "demand", e = tonumber(param.town),
				mode = name == EV_PLACE and MODES[param.mode] and param.mode or nil })
			-- a placement starts here when nothing waits before it: in an
			-- event the build's callback is allowed (see buildFarm)
			if name == EV_PLACE then step(ctx, true) end
		end
		return nil
	end,
	-- what waits is dropped; the cargo, the farms and the demands stay
	onDisable = function(ctx)
		-- auto is kept: switched on again, the farm and its notice are not
		-- told a second time; the round of looks is not, the towns may be
		-- others by then
		local s = ctx.state:get()
		local a = type(s.auto) == "table" and s.auto or nil
		if a then a.look = nil end
		ctx.state:set({ auto = a })
		lastLook = nil
	end,
}

------------------------------------------------------------------------
-- GUI: the card's quote
------------------------------------------------------------------------

local function labels(lang)
	local t = {}
	for k, v in pairs(F.strings) do t[k] = text.get(F.id, k, v, lang) end
	return t
end

local function quote(param)
	local town = type(param) == "table" and tonumber(param.town) or nil
	if not isTown(town) then return nil end
	local t = labels(text.language())
	local id = cargoId()
	return {
		entity = town, t = t, cargo = id, has = demands(town, id),
		farms = #farms(),
	}
end

F.gui = {
	handleEvent = function(ctx, _src, _id, name, param)
		-- the card is for testing: no quote, no card, unless the developer
		-- setting and the development test tools (its buttons' requests)
		-- are on
		if name == EV_QUOTE then return ctx.options.dev_card == true and devTests.on(ctx) and quote(param) or nil end
		return nil
	end,
}

return F
