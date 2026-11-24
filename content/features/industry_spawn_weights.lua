-- New industries in places with a reason: vanilla picks the spot of a new
-- industry (the C++ SpawnIndustries, map generation's CreateIndustries)
-- by the economy's placementParams.distanceWeights, and base spreads raw
-- industries apart (TYPE_RAW VERY_FAR) and keeps half the processing ones
-- away from towns. This loadEconomy modifier rewrites those weights for
-- every climate: processing towards the towns (heavy industry only
-- SOMEWHAT_FAR, a little off them), raw industries off the towns and towards their
-- own kind (industry_spawn_weights/plan.lua). The
-- spot is still vanilla's, only the preference changes, so the weights
-- tilt the choice; how far is measured with the probe
-- (industry_spawn_weights/probe.lua, a development test).
--
-- Load time only: nothing runs during play (the probe aside), nothing is
-- saved. The economy is read when a game starts too, so a new game's
-- first industries follow it; in an existing save only industries placed
-- from then on (vanilla's spawns and attracting: all use the
-- same placement) do.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local plan = require "hummer_age_of_mobility::/features/industry_spawn_weights/plan.lua"
local probe = require "hummer_age_of_mobility::/features/industry_spawn_weights/probe.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "industry_spawn_weights"
F.name = { ja = "産業の出る場所に理由を持たせる", en = "Industries placed with a reason" }
F.description = {
	ja = "新しい産業が出る場所の好み（バニラの重み）を変えます。人手の要る加工の工場は町の近くを好み（公害の大きい重工業は、町から少し離れますが、これまでほどではありません）、農場・牧場・伐採場・鉱山などの原料の産業は、町からこれまでほど遠くには離れず（町のすぐそばは避けたまま）、同じ種類の産業の近くに集まりやすくなります。場所を選ぶのはこれまでどおりバニラで、その好みを傾けるだけです。新しいゲームを始めたときの最初の産業の配置にも効きます。",
	en = "Changes where new industries prefer to appear (vanilla's weights): processing works that need workers prefer to be near towns (heavy industry with much pollution still keeps a little off them, though not as far as before); raw industries (farms, ranches, forests, mines and the like) no longer keep so far from towns (still off their doorsteps) and tend to gather near industries of their own kind. The spot is still chosen by vanilla; only its preferences are tilted. This also applies to the first industries of a new game.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "weights",
		name = { ja = "開発用：重みの形", en = "Developer: weights" },
		tooltip = {
			ja = "測定用。「開発用の試験の機能」もオンのときだけ効き、それ以外はいつも「品目のタグで集める」です。「書き換えない」はバニラの重みで、比べるのに使います。",
			en = "For measuring. Effective only while \"Development test tools\" is on as well; otherwise always \"Gather by cargo tag\". \"Do not rewrite\" uses vanilla's weights, to compare with.",
		},
		values = {
			{ value = plan.MODE_TAG, ja = "品目のタグで集める", en = "Gather by cargo tag" },
			{ value = plan.MODE_TYPE, ja = "種類の名前で集める", en = "Gather by type name" },
			{ value = plan.MODE_NONE, ja = "書き換えない", en = "Do not rewrite" },
		},
		default = 1,
	},
}

-- the development test tools' switch: the probe and the developer
-- setting work only while it is on
local function devOn(ctx)
	return devTests.on(ctx)
end

local function mode(ctx)
	if devOn(ctx) and (ctx.options.weights == plan.MODE_TYPE or ctx.options.weights == plan.MODE_NONE) then
		return ctx.options.weights
	end
	return plan.MODE_TAG
end

F.modifiers = {
	-- no api calls in here: data carries everything needed
	loadEconomy = function(fileName, data, ctx)
		local m = mode(ctx)
		local report, why = plan.apply(data, m)
		if report == nil then
			ctx.log.warn("nothing changed (" .. tostring(why) .. "): " .. tostring(fileName))
			return data
		end
		-- a few lines per economy file per load: which weights each climate
		-- got, and what another mod had set and was kept
		if m == plan.MODE_NONE then
			ctx.log.info(tostring(fileName) .. " (none): left as base has it (developer setting)")
			return data
		end
		ctx.log.info(string.format("%s (%s): %d types changed, %d not in this climate", tostring(fileName), m, #report.changed, report.absent))
		if #report.changed > 0 then ctx.log.info("  " .. table.concat(report.changed, "; ")) end
		if #report.kept > 0 then ctx.log.info("  kept: " .. table.concat(report.kept, "; ")) end
		return data
	end,
}

------------------------------------------------------------------------
-- the probe (development test): asks vanilla's placement, builds nothing
------------------------------------------------------------------------

local function CT(name)
	return api.type.ComponentType[name]
end

-- the middle of a town's bounding box (as base's entity_util.getPosition)
local function townPos(town)
	local ok, x, y = pcall(function()
		local bb = api.engine.getComponent(town, CT("BOUNDING_VOLUME")).bbox
		return (bb.min.x + bb.max.x) / 2, (bb.min.y + bb.max.y) / 2
	end)
	if ok and tonumber(x) and tonumber(y) then return { tonumber(x), tonumber(y) } end
	return nil
end

local function towns()
	local ids = engine.entitiesWith(CT("TOWN"))
	table.sort(ids)
	return ids
end

-- the economy's distanceWeights of a type as the game holds them now (the
-- check that the rewrite reached the game). The engine's map may be
-- userdata that pairs cannot walk: then the keys this feature uses are
-- read one by one.
local function liveWeights(tag)
	local out = {}
	local ok = pcall(function()
		local eco = api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId))
		local dw = eco.placementParams[tag].distanceWeights
		pcall(function()
			for k, v in pairs(dw) do out[tostring(k)] = tonumber(v) end
		end)
		if next(out) == nil then
			-- a type without a tag key has nil there: no holes in the list
			local keys = { "TOWN", "TYPE_RAW" }
			for _, m in ipairs({ plan.MODE_TAG, plan.MODE_TYPE }) do
				local k = plan.sameKey(tag, m)
				if k then keys[#keys + 1] = k end
			end
			for _, k in ipairs(keys) do
				local v = nil
				pcall(function() v = tonumber(dw[k]) end)
				if v ~= nil then out[k] = v end
			end
		end
	end)
	if not ok then return "unknown" end
	return probe.weightsText(out)
end

local function samePoints(tag)
	local out = {}
	for _, id in ipairs(world.idsOfType(tag)) do
		local x, y = world.positionOf(id)
		if x then out[#out + 1] = { x, y } end
	end
	return out
end

local function runJob(ctx, job, n)
	local started = os.time()
	local spots = {}
	for _ = 1, n do
		local p = world.spawnProposal(job.tag, job.town)
		local x, y = nil, nil
		if p then x, y = world.proposalPos(p) end
		if x then spots[#spots + 1] = { x, y } end
	end
	local secs = os.time() - started
	ctx.log.info(probe.line(job, engine.nameOf(job.town), townPos(job.town), spots, n, samePoints(job.tag), liveWeights(job.tag), secs))
end

local function start(ctx, param)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	if type(s.jobs) == "table" and #s.jobs > 0 then
		ctx.log.info("probe already running, " .. #s.jobs .. " pairs left")
		return
	end
	local jobs, n, notes = probe.jobs(param, towns(), world.types())
	if not jobs then
		ctx.log.info("probe not started: " .. tostring(n))
		return
	end
	ctx.log.info(string.format("probe start: %d pairs x %d asks, weights %s%s", #jobs, n, mode(ctx),
		#notes > 0 and " (" .. table.concat(notes, "; ") .. ")" or ""))
	ctx.state:set({ jobs = jobs, n = n, at = os.time() })
end

-- per worker, only to skip work: one look at the state a second
local lastLook = nil

local function step(ctx)
	local now = os.time()
	if lastLook == now then return end
	lastLook = now
	local s = ctx.state:get()
	if ctx.state:broken() or type(s.jobs) ~= "table" or #s.jobs == 0 then return end
	local job = table.remove(s.jobs, 1)
	-- saved before the calls: a pair that fails is not asked again
	ctx.state:set(s)
	if type(job) == "table" and tonumber(job.town) and type(job.tag) == "string" then
		runJob(ctx, { town = tonumber(job.town), tag = job.tag }, tonumber(s.n) or probe.N)
	end
	if #s.jobs == 0 then
		ctx.log.info("probe done in " .. tostring(now - (tonumber(s.at) or now)) .. " s")
		ctx.state:set({})
	end
end

F.gameScript = {
	events = { probe.EV },
	-- jobs: the pairs left to ask ({ { town, tag } }); n: asks per pair;
	-- at: os.time of the start. Empty when no probe runs.
	stateVersion = 1,
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		-- nothing to look at unless the tools are on (a probe left in the
		-- state goes on once they are on again)
		if not devOn(ctx) then return end
		step(ctx)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= probe.EV then return nil end
		if devOn(ctx) then start(ctx, param) else devTests.refuse(name) end
		return nil
	end,
	onDisable = function(ctx)
		ctx.state:set({})
		lastLook = nil
	end,
}

return F
