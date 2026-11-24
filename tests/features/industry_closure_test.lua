-- industry_closure: closing an industry and attracting one for money, at
-- once. The costs (index-linked, a closure above an attraction), the money
-- check, the game script's queue (one request at a time, billed only once
-- the result is seen), the GUI quotes, the cards, and nothing while off.
local T = ...

local f = T.feature("industry_closure")
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local panel = require "hummer_age_of_mobility::/features/industry_closure/panel.lua"
local P = require "hummer_age_of_mobility::/core/price_index.lua"

local ID = "hummer_age_of_mobility"
local EV_CLOSE = "industry_closure.close"
local EV_ATTRACT = "industry_closure.attract"
local EV_QUOTE_CLOSE = "industry_closure.quote_close"
local EV_QUOTE_TOOL = "industry_closure.quote_tool"
local EV_RESULT = "industry_closure.result"
local OTHER = 6

local COAL = "industry/coal_mine.con"
local FARM = "industry/farm.con"
local LANDMARK = "landmark/tower.con"
-- the cargo as the construction files name it, and the repository's
local TOOLS, COALC = "::/cargos/tools/tools.cargo", "::/cargos/coal/coal.cargo"
local FERT, GRAIN = "::/cargos/fertilizer/fertilizer.cargo", "::/cargos/grain/grain.cargo"
local CARGO = {
	[TOOLS] = { id = 11, name = "Tools", icon = "cargos/tools@2x.tga" },
	[COALC] = { id = 12, name = "Coal", icon = "cargos/coal@2x.tga" },
	[FERT] = { id = 13, name = "Fertilizer", icon = "cargos/fertilizer@2x.tga" },
	[GRAIN] = { id = 14, name = "Grain", icon = "cargos/grain@2x.tga" },
}
local RES = {
	-- as base's coal mine: the tools only boost it (input 0 in the
	-- production rule, the booster rule takes them)
	[COAL] = { id = 1, placementTag = "coal_mine", isIndustry = true, availability = { yearFrom = 0, yearTo = 0 },
		description = { name = "Coal mine", icon = "ui/construction/industry/coal_mine@2x.tga" },
		updateScript = { params = { stockListConfig = {
			stocks = { { type = "INPUT_STOCK", cargoType = TOOLS, capacity = 100 }, { type = "OUTPUT_STOCK", cargoType = COALC, capacity = 400 } },
			rules = { { input = { { 0 } }, output = { [COALC] = 16 }, capacity = 20 }, { input = { { 13 } }, output = {}, capacity = 4, booster = true } },
		} } } },
	-- a farm taking fertilizer (a fixture; the engine's lists as userdata)
	[FARM] = { id = 2, placementTag = "farm", isIndustry = true, availability = {},
		description = { name = "Farm", icon = "ui/construction/industry/farm@2x.tga" },
		updateScript = { params = { stockListConfig = {
			stocks = T.mock.userdata({ { type = "INPUT_STOCK", cargoType = FERT, capacity = 50 }, { type = "OUTPUT_STOCK", cargoType = GRAIN, capacity = 400 } }),
			rules = T.mock.userdata({ { input = T.mock.userdata({ T.mock.userdata({ 2 }) }), output = { [GRAIN] = 8 }, capacity = 20 } }),
		} } } },
	[LANDMARK] = { id = 3, placementTag = "tower", isIndustry = true, description = { name = "Tower" }, metadata = { company = { perkCategory = "LANDMARK" } } },
}

-- os.time as the tests move it (the feature waits real seconds)
local realTime = os.time
local now = 1000000
os.time = function() return now end

-- A world with a town (50), a coal mine (100, construction 200) and the
-- engine calls the feature makes. w.removeWorks / w.buildWorks: the
-- commands do what they ask (removed / built at once, as vanilla's
-- comment says commands from update run immediately).
local function game(opts)
	opts = opts or {}
	local w = T.mock.world()
	P._resetForTests()
	world._resetForTests()
	world._resetNames()
	w.year = opts.year or 1900
	w.balance = opts.balance or 10000000
	w.removeWorks = opts.removeWorks ~= false
	w.buildWorks = opts.buildWorks ~= false
	w.segs = opts.segs or { 701, 702 }
	w.spawnFails = opts.spawnFails
	w.add(50, "TOWN", {})
	w.add(100, "INDUSTRY", { construction = 200, level = opts.level or 1, stockList = 300, manualDevelopment = opts.manual })
	w.add(200, "CONSTRUCTION", {
		fileName = opts.fileName or COAL,
		industries = T.mock.userdata(opts.industries or { 100 }),
		depots = T.mock.userdata(opts.depots or {}),
		townBuildings = T.mock.userdata({}),
	})
	for _, s in ipairs(w.segs) do w.entities[s] = true end
	if opts.playerOwned then w.add(100, "PLAYER_OWNED", { player = 99 }) end
	w.nextId = 1000
	w.builds = {}
	api.type.JournalEntry = { Type = { OTHER = OTHER }, new = function() return { category = {} } end }
	api.type.Vec3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
	api.type.Context = { new = function() return { ctx = true } end }
	api.res.constructionRep = {
		find = function(name) return RES[name] and RES[name].id or -1 end,
		get = function(id)
			for _, r in pairs(RES) do if r.id == id then return r end end
			error("no such resource")
		end,
		getAll = function()
			local out = {}
			for name, r in pairs(RES) do out[r.id] = name end
			return out
		end,
	}
	api.res.getBaseConfig = function() return { economyId = "temperate.eco" } end
	api.res.cargoTypeRep = {
		find = function(name) return CARGO[name] and CARGO[name].id or -1 end,
		get = function(id)
			for _, c in pairs(CARGO) do if c.id == id then return c end end
			error("no such cargo")
		end,
	}
	api.res.economyRep = {
		find = function() return 7 end,
		get = function() return { placementParams = opts.placement or { coal_mine = {}, farm = {} } } end,
	}
	api.engine.util.finance = { getPlayersBalance = function() return w.balance end }
	api.engine.util.construction = { findSegmentsToDelete = function(_c) return T.mock.userdata(w.segs) end }
	api.engine.util.proposal = {
		createProposalRemove = function(c, ctx) return { remove = c, ctx = ctx, toRemove = T.mock.userdata(w.toRemove or { c, 100 }) } end,
		makeSegmentsRemoveProposal = function(list) return { segments = list } end,
		makeIndustrySpawnProposal = function(tag, town)
			if w.spawnFails then return nil end
			return { spawn = tag, town = town, constructionsToAdd = { { transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1500, -2300, 40, 1 } } } }
		end,
	}
	api.cmd.makeWorldBuildProposalCmd = function(p, ctx, ignore, player, dust)
		local c = { kind = "build", p = p, ctx = ctx, ignore = ignore, player = player, dust = dust }
		w.builds[#w.builds + 1] = c
		if p.remove and w.removeWorks then
			w.entities[p.remove] = nil
			w.entities[100] = nil
			w.byType.INDUSTRY[100] = nil
		elseif p.spawn and w.buildWorks then
			local ind, con = w.nextId, w.nextId + 1
			w.nextId = w.nextId + 2
			w.add(ind, "INDUSTRY", { construction = con, level = 1 })
			w.add(con, "CONSTRUCTION", { fileName = p.spawn == "farm" and FARM or COAL, industries = T.mock.userdata({ ind }),
				transf = p.constructionsToAdd[1].transf,
				depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
		elseif p.segments then
			for _, s in ipairs(p.segments) do w.entities[s] = nil end
		end
		return c
	end
	api.cmd.makeJournalLogEntryCmd = function(e, logs) return { kind = "journallog", e = e, logs = logs } end
	api.cmd.makeJournalBookAssetCmd = function(player, entry, pos) return { kind = "journal", player = player, entry = entry, pos = pos } end
	w.modParams = opts.modParams or {}
	-- one update of a new worker (its once-a-second look starts afresh),
	-- a second later
	w.names = opts.names or { "industry_closure" }
	w.tick = function()
		now = now + 1
		T.worker(w.names, w).update(nil, w.state, 1)
	end
	w.event = function(name, p)
		return T.worker(w.names, w).handleEvent(nil, w.state, "", ID, name, p)
	end
	w.gui = function(name, p)
		return T.worker(w.names, w).guiHandleEvent(nil, w.state, w.guiState, "", ID, name, p)
	end
	w.kinds = function(kind)
		local out = {}
		for _, c in ipairs(w.sent) do if c.kind == kind then out[#out + 1] = c end end
		return out
	end
	return w
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.industry_closure or {}
end

------------------------------------------------------------------------
-- costs
------------------------------------------------------------------------

T.test("cost: closure = base x level x price index, attraction = base x share x index", function()
	local o = { close_cost = 2000000, attract_share = 0.25 }
	T.eq(cost.closure(1, 1, o), 2000000)
	T.eq(cost.closure(3, 1, o), 6000000)
	T.eq(cost.attraction(1, o), 500000)
	-- 1950: the price index 1.015^50
	local p50 = P.priceAt(1950)
	T.eq(cost.closure(1, p50, o), math.floor(2000000 * p50 + 0.5))
	T.eq(cost.attraction(p50, o), math.floor(500000 * p50 + 0.5))
	T.truthy(cost.closure(1, p50, o) > cost.closure(1, 1, o), "index-linked")
end)

T.test("cost: a closure always costs more than an attraction, for every setting", function()
	local closeValues, shareValues = f.params[1].values, f.params[2].values
	for _, c in ipairs(closeValues) do
		for _, s in ipairs(shareValues) do
			local o = { close_cost = c.value, attract_share = s.value }
			for _, idx in ipairs({ 1, 2.1, 6.0 }) do
				T.truthy(cost.closure(1, idx, o) > cost.attraction(idx, o), "close " .. c.value .. " share " .. s.value)
				-- "much more" (D-20261115-59): at least four times
				T.truthy(cost.closure(1, idx, o) >= 4 * cost.attraction(idx, o))
			end
		end
	end
	-- a share of 1 or more (not a setting) falls back below 1
	T.truthy(cost.attraction(1, { close_cost = 1000, attract_share = 2 }) < cost.closure(1, 1, { close_cost = 1000 }))
end)

T.test("cost: the default closure is early-game money, not a cleaning-plant price", function()
	local o = { close_cost = f.params[1].values[f.params[1].default].value, attract_share = f.params[2].values[f.params[2].default].value }
	-- vanilla's first loan offer is 5-10 million: a level-1 closure in 1900
	-- stays below half of the smallest one
	T.truthy(cost.closure(1, 1, o) <= 2500000)
	T.eq(cost.attraction(1, o), 500000)
end)

T.test("cost: odd inputs (nil level, level 0, nil / NaN / negative index) fall back", function()
	local o = { close_cost = 1000, attract_share = 0.5 }
	T.eq(cost.stage(nil), 1); T.eq(cost.stage(0), 1); T.eq(cost.stage(2.7), 2)
	T.eq(cost.closure(nil, nil, o), 1000)
	T.eq(cost.closure(1, 0 / 0, o), 1000)
	T.eq(cost.closure(1, -3, o), 1000)
	T.eq(cost.attraction(nil, nil), math.floor(cost.DEFAULT_CLOSE * cost.DEFAULT_SHARE + 0.5))
end)

T.test("cost: enough money - nil is infinite money, unreadable is not enough", function()
	T.eq(cost.enough(nil, 5), true)
	T.eq(cost.enough(5, 5), true)
	T.eq(cost.enough(4, 5), false)
	T.eq(cost.enough(false, 5), false)
	T.eq(cost.money(1234567), "1,234,567"); T.eq(cost.money(-1000), "-1,000"); T.eq(cost.money(12), "12")
end)

------------------------------------------------------------------------
-- what may be closed
------------------------------------------------------------------------

T.test("closable: an industry alone in its construction; player, scenario, depot, landmark, gone are not", function()
	game()
	local info = world.closable(100)
	T.eq(info.construction, 200); T.eq(info.level, 1); T.eq(info.tag, "coal_mine")
	T.eq(select(2, world.closable(999)), "gone")
	T.eq(select(2, world.closable(nil)), "gone")
	game({ playerOwned = true })
	T.eq(select(2, world.closable(100)), "player")
	game({ manual = true })
	T.eq(select(2, world.closable(100)), "manual")
	game({ depots = { 5 } })
	T.eq(select(2, world.closable(100)), "protected")
	game({ industries = { 100, 101 } })
	T.eq(select(2, world.closable(100)), "protected")
	game({ fileName = LANDMARK })
	T.eq(select(2, world.closable(100)), "protected")
end)

------------------------------------------------------------------------
-- closing
------------------------------------------------------------------------

T.test("close: queued by the event, sent by update, billed once it is gone, roads cleared after", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	T.eq(#w.builds, 0, "handleEvent only queues")
	T.eq(#slice(w).queue, 1)
	w.tick()
	T.eq(#w.builds, 1)
	local b = w.builds[1]
	T.eq(b.p.remove, 200); T.eq(b.ignore, true); T.eq(b.player, false); T.eq(b.dust, true)
	T.eq(#w.kinds("journal"), 0, "not billed before the result is seen")
	w.tick()
	local j = w.kinds("journal")
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -2000000)
	T.eq(j[1].entry.category.type, OTHER)
	T.eq(j[1].player, 99)
	-- the dead-end roads, after the industry is gone (vanilla: in the
	-- removal's callback)
	T.eq(#w.builds, 2)
	T.eq(#w.builds[2].p.segments, 2)
	T.eq(slice(w).last.r, "closed")
	T.eq(slice(w).busy, nil)
	T.eq(w.logsWith("closed e100"), 1)
	T.eq(w.logsWith("road pieces cleared 2 of 2"), 1)
	-- nothing more
	w.tick()
	T.eq(#w.builds, 2); T.eq(#w.kinds("journal"), 1)
end)

-- regression (review of the merge with the upgrades branch): a rebuild may put
-- the industry in a construction with a new id, which checkClose takes as
-- closed; a closure is not sent while industry_upgrades has a job on it
T.test("close: refused while an industry_upgrades rebuild of it waits, nothing sent or billed", function()
	local w = game({ names = { "industry_closure", "industry_upgrades" } })
	w.state.data = w.state.data or { core = {}, f = {}, v = {} }
	w.state.data.f.industry_upgrades = { emissionFactors = {}, known = {}, jobs = { ["200"] = { step = 1, from = 0, seed = 1, cost = 0, name = "Coal mine", industry = 100 } } }
	w.state.data.v.industry_upgrades = 1
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	for _, b in ipairs(w.builds) do T.eq(b.p.remove, nil, "no removal sent") end
	T.eq(#w.kinds("journal"), 0, "nothing billed")
	T.eq(slice(w).last.r, "upgrading")
	T.eq(w.logsWith("upgrade rebuild of it is under way"), 1)
	-- the rebuild done (job gone): the closure goes ahead
	w.state.data.f.industry_upgrades.jobs = {}
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	local removed = false
	for _, b in ipairs(w.builds) do if b.p.remove == 200 then removed = true end end
	T.truthy(removed, "sent once no job waits")
end)

T.test("close: the cost follows the price index and the level", function()
	local w = game({ year = 1950, level = 2, names = { "industry_closure", "price_index" } })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	local j = w.kinds("journal")
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -math.floor(2000000 * 2 * P.priceAt(1950) + 0.5))
	-- price_index off: index 1
	w = game({ year = 1950, names = { "industry_closure", "price_index" }, modParams = { price_index = 1 } })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(w.kinds("journal")[1].entry.amount, -2000000)
end)

T.test("month summary and events: results counted by month, the event carries time, month, name, town", function()
	local w = game()
	-- the mock's year is 1200 ms: a month is 100
	w.gameTime = 250
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	local last = slice(w).last
	T.eq(last.r, "closed"); T.eq(last.t, 250); T.eq(last.month, 2); T.eq(last.name, "e100"); T.eq(last.town, nil)
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	last = slice(w).last
	T.eq(last.r, "attracted"); T.eq(last.town, 50); T.eq(last.name, "e50"); T.eq(last.tag, "farm")
	-- not a town: a failure, counted as failed, nothing billed
	w.event(EV_ATTRACT, { town = 51, type = "farm" })
	w.tick()
	local ms = slice(w).month_summary
	T.eq(ms.month, 2)
	T.eq(ms.v.closed, 1); T.eq(ms.v.close_cost, 2000000)
	T.eq(ms.v.attracted, 1); T.eq(ms.v.attract_cost, 500000)
	T.eq(ms.v.failed, 1)
	-- every result in recent with its number, oldest first
	local rec = slice(w).recent
	T.eq(#rec, 3); T.eq(rec[1].n, 1); T.eq(rec[3].n, 3); T.eq(rec[3].r, "failed")
	-- the next month starts afresh
	w.gameTime = 330
	w.event(EV_ATTRACT, { town = 51, type = "farm" })
	w.tick()
	ms = slice(w).month_summary
	T.eq(ms.month, 3)
	T.eq(ms.v.closed, 0); T.eq(ms.v.attracted, 0); T.eq(ms.v.failed, 1); T.eq(ms.v.close_cost, 0)
	-- the month before stays readable until the one after
	local prev = slice(w).month_summary_prev
	T.eq(prev.month, 2); T.eq(prev.v.closed, 1); T.eq(prev.v.failed, 1)
	w.event(EV_ATTRACT, { town = 51, type = "farm" })
	w.tick()
	T.eq(slice(w).month_summary.v.failed, 2); T.eq(slice(w).month_summary_prev.month, 2, "the same month: prev stays")
end)

T.test("month summary: no game time, no summary; the result is still kept", function()
	local w = game()
	w.components[0] = {}
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "closed")
	T.eq(slice(w).last.month, nil)
	T.eq(slice(w).month_summary, nil)
end)

T.test("close: not enough money - nothing sent, nothing billed, the result says so", function()
	local w = game({ balance = 1999999 })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "poor")
	T.eq(w.logsWith("not enough money"), 1)
	T.truthy(w.entities[100], "still there")
	local r = w.gui(EV_RESULT, { kind = "close", entity = 100 })
	T.truthy(r.text:find("2,000,000", 1, true), r.text)
end)

T.test("close: infinite money (balance nil) and unreadable money go ahead", function()
	local w = game()
	w.balance = nil
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 1)
	w = game()
	api.engine.util.finance.getPlayersBalance = function() error("std::exception") end
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 1)
	T.eq(w.logsWith("balance before unreadable"), 1)
end)

T.test("close: a removal that does not happen bills nothing (after the timeout)", function()
	local w = game({ removeWorks = false })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	for _ = 1, 5 do w.tick() end
	T.truthy(slice(w).busy ~= nil, "still waiting")
	now = now + 30
	w.tick()
	T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "failed")
	T.eq(slice(w).busy, nil)
	T.eq(w.logsWith("still standing"), 1)
end)

T.test("close: a player-owned industry is refused in the game script too", function()
	local w = game({ playerOwned = true })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "player")
end)

T.test("queue: a request twice is kept once, one request at a time, at most 8 wait", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.event(EV_CLOSE, { industry = 100 })
	T.eq(#slice(w).queue, 1)
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	T.eq(#slice(w).queue, 2)
	w.tick()
	-- the closure is running: the attraction waits
	T.eq(#w.builds, 1)
	w.event(EV_CLOSE, { industry = 100 })
	T.eq(#slice(w).queue, 1, "the running one is not queued again")
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	w.tick()
	T.eq(w.builds[#w.builds].p.spawn, "farm")
	-- the same town and type again is the same request; another type is not
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	T.eq(slice(w).queue, nil)
	w.event(EV_ATTRACT, { town = 50, type = "coal_mine" })
	T.eq(#slice(w).queue, 1)
	slice(w).queue = nil
	w.state.data.f.industry_closure.queue = nil
	for i = 1, 12 do w.event(EV_ATTRACT, { town = 500 + i, type = "farm" }) end
	T.eq(#slice(w).queue, 8)
	T.eq(w.logsWith("request dropped"), 4)
	-- bad params are ignored
	w = game()
	w.event(EV_CLOSE, nil); w.event(EV_CLOSE, { industry = "x" }); w.event(EV_ATTRACT, { town = 50 })
	T.eq(slice(w).queue, nil)
end)

T.test("build events: nothing is sent between a build's pre and post event", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.event("onPreBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 0)
	w.event("onPostBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 1)
	-- a pre without its post holds the work 30 s at most
	w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.event("onPreBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 0)
	now = now + 31
	w.tick()
	T.eq(#w.builds, 1)
	T.eq(w.logsWith("pre event came without its post"), 1)
end)

T.test("close: a removal that would take more than the industry's own parts is not sent", function()
	local w = game()
	-- a player's road joined to it would go with it
	w.toRemove = { 200, 100, 4242 }
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "protected")
	T.eq(w.logsWith("would take more than"), 1)
	-- its own parts are fine
	w = game()
	w.components[200].CONSTRUCTION.frozenEdges = T.mock.userdata({ 4242 })
	w.toRemove = { 200, 100, 4242 }
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 1)
end)

T.test("close: the vanilla closure log entry is sent with the bill", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	local l = w.kinds("journallog")
	T.eq(#l, 1)
	T.eq(l[1].logs[1][1], "industry_closed_coal_mine"); T.eq(l[1].logs[1][2], 1)
end)

T.test("close: the construction id taken again by something else counts as gone; an unreadable engine never bills", function()
	local w = game({ removeWorks = false })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	w.components[200].CONSTRUCTION = { fileName = "street/other.con" }
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	w = game({ removeWorks = false })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	api.engine.entityExists = function() error("std::exception") end
	w.tick()
	T.eq(#w.kinds("journal"), 0)
	now = now + 30
	w.tick()
	T.eq(#w.kinds("journal"), 0); T.eq(slice(w).last.r, "failed")
end)

T.test("close: a hook that fails after the bill does not bill again", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	local real = world.sendSegmentsRemove
	world.sendSegmentsRemove = function() error("boom") end
	w.tick()
	world.sendSegmentsRemove = real
	T.eq(#w.kinds("journal"), 1)
	for _ = 1, 3 do w.tick() end
	T.eq(#w.kinds("journal"), 1)
	T.eq(slice(w).busy, nil)
end)

T.test("build events: no state write for the player's builds while nothing waits", function()
	local w = game()
	w.event("onPreBuildProposal", {})
	T.eq(slice(w).inBuild, nil)
	local sets = w.state.sets
	w.event("onPostBuildProposal", {})
	T.eq(w.state.sets, sets)
end)

T.test("result: the outcome of one entity is kept while others follow", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.truthy(w.gui(EV_RESULT, { kind = "attract", entity = 50 }).text:find("Attracted", 1, true))
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("Closed", 1, true))
	T.eq(#slice(w).recent, 2)
end)

T.test("quote: none in the map editor", function()
	local w = game()
	local real = api.engine.config.getModParams
	api.engine.config.getModParams = function()
		local t = real()
		t[""] = { isMapEditor = true }
		return t
	end
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }), nil)
	T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }), nil)
end)

------------------------------------------------------------------------
-- attracting
------------------------------------------------------------------------

T.test("attract: built near the town, billed once there is one more of the type", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(#w.builds, 1)
	local b = w.builds[1]
	T.eq(b.p.spawn, "farm"); T.eq(b.p.town, 50); T.eq(b.ignore, false); T.eq(b.player, false)
	T.eq(#w.kinds("journal"), 0)
	w.tick()
	local j = w.kinds("journal")
	T.eq(#j, 1)
	T.eq(j[1].entry.amount, -500000)
	T.eq(slice(w).last.r, "attracted")
	T.eq(w.logsWith("attracted farm (industry 1000) near e50"), 1)
	T.eq(w.logsWith("x 1500 y -2300"), 1)
	T.eq(w.logsWith("farm now 1"), 1)
end)

T.test("attract: a vanilla closure of the same type in the same seconds does not hide the new one", function()
	local w = game()
	-- a farm stands already
	w.add(900, "INDUSTRY", { construction = 901, level = 1 })
	w.add(901, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 900 }), depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	-- vanilla closes the old farm while the new one goes up
	w.entities[900] = nil
	w.byType.INDUSTRY[900] = nil
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	T.eq(slice(w).last.r, "attracted")
end)

T.test("attract: a vanilla spawn of the same type elsewhere is not taken for ours", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	-- vanilla places a farm far away in the same seconds
	w.add(950, "INDUSTRY", { construction = 951, level = 1 })
	w.add(951, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 950 }), depots = T.mock.userdata({}),
		townBuildings = T.mock.userdata({}), transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 9000, 9000, 0, 1 } })
	w.tick()
	T.eq(#w.kinds("journal"), 0)
	-- ours goes up where proposed
	w.add(960, "INDUSTRY", { construction = 961, level = 1 })
	w.add(961, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 960 }), depots = T.mock.userdata({}),
		townBuildings = T.mock.userdata({}), transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1510, -2290, 40, 1 } })
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	T.eq(w.logsWith("attracted farm (industry 960)"), 1)
	T.eq(w.logsWith("position not compared"), 0)
end)

T.test("attract: a position that cannot be read takes the first new one, and says so", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.add(960, "INDUSTRY", { construction = 961, level = 1 })
	w.add(961, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 960 }), depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	T.eq(w.logsWith("position not compared"), 1)
end)

T.test("settings: no attraction share of 1/2, default 1/4", function()
	local p = f.params[2]
	for _, v in ipairs(p.values) do T.truthy(v.value <= 0.25, tostring(v.value)) end
	T.eq(p.values[p.default].value, 0.25)
end)

T.test("attract: vanilla finds no place - nothing sent, nothing billed", function()
	local w = game({ spawnFails = true })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "noplace")
	T.eq(w.logsWith("vanilla found no place"), 1)
	local r = w.gui(EV_RESULT, { kind = "attract", entity = 50 })
	T.truthy(r.text:find("No place", 1, true), r.text)
end)

T.test("attract: a build that leaves nothing bills nothing (after the timeout)", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "coal_mine" })
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 0)
	now = now + 30
	w.tick()
	T.eq(#w.kinds("journal"), 0)
	T.eq(slice(w).last.r, "failed")
	T.eq(w.logsWith("nothing built after 30 s"), 1)
end)

T.test("attract: not a town, a type of another climate, not enough money", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 100, type = "farm" })
	w.tick()
	T.eq(#w.builds, 0); T.eq(slice(w).last.r, "failed")
	w = game()
	w.event(EV_ATTRACT, { town = 50, type = "rubber_farm" })
	w.tick()
	T.eq(#w.builds, 0); T.eq(slice(w).last.r, "failed")
	w = game({ balance = 499999 })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0); T.eq(slice(w).last.r, "poor")
	w.balance = 500000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 1)
end)

------------------------------------------------------------------------
-- GUI quotes and the result
------------------------------------------------------------------------

T.test("quote: closure cost, money check, why not", function()
	local w = game({ level = 2 })
	local q = w.gui(EV_QUOTE_CLOSE, { industry = 100 })
	T.eq(q.ok, true); T.eq(q.cost, 4000000); T.eq(q.costText, "4,000,000"); T.eq(q.enough, true)
	T.eq(q.name, "e100")
	T.truthy(q.t.close_button:find("{1}", 1, true))
	T.eq(panel.fill(q.t.close_button, "$4,000,000"), "Close for $4,000,000", "the cost leads the button, as in vanilla")
	w.balance = 3999999
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }).enough, false)
	w.balance = nil
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }).enough, true)
	-- the game's money format when there is one
	api.util.formatMoney = function(v) return "$" .. v end
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }).costText, "$4000000")
	api.util.formatMoney = nil
	w = game({ depots = { 5 } })
	q = w.gui(EV_QUOTE_CLOSE, { industry = 100 })
	T.eq(q.ok, false); T.truthy(q.why:find("depot", 1, true), q.why)
	T.eq(w.gui(EV_QUOTE_CLOSE, nil).ok, false)
end)

T.test("strawberries: the farm stays out of the attraction list (no placement tag, not in the climate's list)", function()
	local file = io.open(T.root .. "/content/industries/strawberry_farm/strawberry_farm.con.lua")
	local src = file:read("*a")
	file:close()
	T.truthy(src:find("placementTag = nil", 1, true), "the farm has no placement tag")
	local defs = require "hummer_age_of_mobility::/features/strawberries/defs.lua"
	local eco = { placementParams = { farm = {} } }
	defs.addCategory(eco)
	local n = 0
	for _ in pairs(eco.placementParams) do n = n + 1 end
	T.eq(n, 1, "the economy's placementParams untouched")
end)

T.test("result: in progress while queued or running, then the outcome", function()
	local w = game()
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("No result", 1, true))
	w.event(EV_CLOSE, { industry = 100 })
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("progress", 1, true))
	w.tick()
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("progress", 1, true))
	w.tick()
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("Closed (2,000,000 paid)", 1, true))
	-- another entity has no result
	T.truthy(w.gui(EV_RESULT, { kind = "attract", entity = 100 }).text:find("No result", 1, true))
end)

------------------------------------------------------------------------
-- off
------------------------------------------------------------------------

T.test("off: no queue, no command, no bill, no quote", function()
	local w = game({ modParams = { industry_closure = 1 } })
	w.event(EV_CLOSE, { industry = 100 })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(#w.builds, 0); T.eq(#w.kinds("journal"), 0)
	T.eq(w.state.data, nil)
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }), nil)
	T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }), nil)
end)

T.test("off after on: what waits is dropped", function()
	local w = game()
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	w.modParams = { industry_closure = 1 }
	w.tick()
	T.eq(next(slice(w)), nil)
	w.modParams = {}
	w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 0, "the closure sent before is not billed")
end)

T.test("forEach: no engine call inside the walk when counting a type", function()
	local w = game()
	-- the mock raises on any engine call made from inside the walk
	T.eq(world.countOfType("coal_mine"), 1)
	T.eq(world.countOfType("farm"), 0)
	T.truthy(w ~= nil)
end)

------------------------------------------------------------------------
-- the cards
------------------------------------------------------------------------

local function builtin()
	local b = { type = { Orientation = { Horizontal = "h", Vertical = "v" } } }
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

-- every text and button of a tree, in order
local function flat(node, out)
	out = out or { texts = {}, buttons = {} }
	if type(node) ~= "table" then return out end
	if node.w == "TextView" then out.texts[#out.texts + 1] = node.text end
	if node.w == "Button" then out.buttons[#out.buttons + 1] = node end
	for _, k in ipairs({ "content", "layout" }) do flat(node[k], out) end
	for _, c in ipairs(node.children or {}) do flat(c, out) end
	-- base's ContentCard (mocked below: its params kept in p)
	for _, c in ipairs(node.p and node.p.extraChildrenPermanent or {}) do flat(c, out) end
	return out
end

-- every TextView of a tree, with its class
local function textViews(node, out)
	out = out or {}
	if type(node) ~= "table" then return out end
	if node.w == "TextView" then out[#out + 1] = node end
	for _, k in ipairs({ "content", "layout" }) do textViews(node[k], out) end
	for _, c in ipairs(node.children or {}) do textViews(c, out) end
	for _, c in ipairs(node.p and node.p.extraChildrenPermanent or {}) do textViews(c, out) end
	return out
end

local function quote(w, name, p)
	return w.gui(name, p)
end

-- the classes of a node
local function hasClass(node, class)
	local c = type(node) == "table" and node.meta and node.meta.class or ""
	for part in tostring(c):gmatch("[^,%s]+") do
		if part == class then return true end
	end
	return false
end

-- every node of a widget kind, in order
local function all(node, w, out)
	out = out or {}
	if type(node) ~= "table" then return out end
	if node.w == w then out[#out + 1] = node end
	for _, k in ipairs({ "content", "layout" }) do all(node[k], w, out) end
	for _, c in ipairs(node.children or {}) do all(c, w, out) end
	return out
end

T.test("card: closure - the lead and the cost button, confirm, sent; without money the lack and a greyed button", function()
	local w = game()
	local q = quote(w, EV_QUOTE_CLOSE, { industry = 100 })
	local b = builtin()
	T.eq(panel.closureTitle(q), "Closure")
	local node = panel.closure(b, q, { step = "idle" }, {})
	T.eq(node.w, "Component", "a body for base's ContentCard")
	local got = flat(node)
	T.eq(got.texts[1], q.t.close_lead)
	T.eq(#got.buttons, 1)
	T.eq(got.texts[2], "Close for 2,000,000", "the cost leads the button")
	T.eq(got.buttons[1].meta.enabled, true)
	T.truthy(hasClass(got.buttons[1], "primary"), "it pays: primary")
	T.truthy(hasClass(got.buttons[1], "aom-pay-button"), "the card's width wide")
	got = flat(panel.closure(b, q, { step = "confirm" }, {}))
	T.truthy(got.texts[1]:find("e100", 1, true)); T.truthy(got.texts[1]:find("cannot be undone", 1, true))
	T.eq(#got.buttons, 2)
	T.truthy(hasClass(got.buttons[1], "primary")); T.truthy(hasClass(got.buttons[2], "secondary"))
	T.truthy(hasClass(got.buttons[1], "aom-pay-button")); T.eq(hasClass(got.buttons[2], "aom-pay-button"), false)
	T.eq(got.texts[2], "Close for 2,000,000"); T.eq(got.texts[3], "Cancel")
	got = flat(panel.closure(b, q, { step = "sent", result = "done" }, {}))
	T.eq(got.texts[1], q.t.close_sent)
	T.eq(got.texts[2], "done")
	w.balance = 10
	q = quote(w, EV_QUOTE_CLOSE, { industry = 100 })
	for _, step in ipairs({ "idle", "confirm" }) do
		got = flat(panel.closure(b, q, { step = step }, {}))
		-- greyed, why in its tooltip with the shortfall; no warning line
		-- (D-20261117-45)
		T.eq(got.texts[1], q.t.close_lead, step)
		T.eq(#got.buttons, 1, step)
		T.eq(got.buttons[1].meta.enabled, false, step .. ": no closing without money")
		T.eq(got.buttons[1].meta.tooltip, "Not enough money (" .. q.shortText .. " short)", step)
		T.truthy(hasClass(got.buttons[1], "primary"), step)
		T.truthy(hasClass(got.buttons[1], "aom-pay-button"), step .. ": greyed, still the card's width")
	end
	T.eq(q.shortText, "1,999,990", "the cost less the money")
	for _, tv in ipairs(all(panel.closure(b, q, {}, {}), "TextView")) do T.eq(hasClass(tv, "warning"), false, "no warning line") end
	-- no quote (off): no card
	T.eq(panel.closure(b, nil, {}, {}), nil)
	-- not closable: the reason only
	w = game({ playerOwned = true })
	got = flat(panel.closure(b, quote(w, EV_QUOTE_CLOSE, { industry = 100 }), {}, {}))
	T.eq(#got.buttons, 0); T.truthy(got.texts[1]:find("player", 1, true))
	-- an odd quote (no labels, no cost): the keys, no error
	got = flat(panel.closure(b, { ok = true, enough = true }, {}, {}))
	T.eq(got.texts[1], "close_lead")
end)

T.test("plugins: the closure card in the industry window, none in the town window; mount asks, confirm sends after the click", function()
	local w = game()
	local R = { plugins = {}, joins = {}, mounts = {}, states = {} }
	R.RegisterPluginRecipe = function(ext, name, fn)
		R.plugins[name] = { ext = ext, fn = fn }
		return name
	end
	R.useState = function(init)
		R.n = R.n + 1
		local key = R.n
		if R.states[key] == nil then R.states[key] = { v = init } end
		local cell = R.states[key]
		return { old = function() return cell.v end, set = function(_, x) cell.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = builtin()
	w.modules["/gui/main/content_card.tl"] = { ContentCard = function(p) return { w = "ContentCard", p = p } end }
	w.modules["/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = "IEOW" }
	w.modules["/gui/entity_window/town/town_eow.script.tl"] = { TownEowExtensionPoint = "TEOW" }
	api.gui = { fireGuiScriptEvent = function(id, name, p) return w.gui(name, p) end }
	local ex = T.mock.useFn("hummer_age_of_mobility::/features/industry_closure/panel.script@AoM_IndustryClosure")
	T.eq(ex, "AoM_IndustryClosure")
	T.eq(R.plugins.AoM_IndustryClosure.ext, "IEOW")
	-- the attraction moved to the build menu's perks (D-20261118-11)
	T.eq(R.plugins.AoM_IndustryAttraction, nil, "no card in the town window")
	local function render(name, params)
		R.n, R.mounts = 0, {}
		local tree = R.plugins[name].fn({ is_react_ref_info = true }, params)
		return tree
	end
	-- first render: empty, then the mount asks for the quote
	local tree = render("AoM_IndustryClosure", { entityId = 100, gameCtx = {} })
	T.eq(#flat(tree).buttons, 0)
	for _, m in ipairs(R.mounts) do m() end
	tree = render("AoM_IndustryClosure", { entityId = 100, gameCtx = {} })
	-- the heading with the AoM tag, base's ContentCard holding the body
	local box = tree.children[1]
	T.eq(box.children[1].layout.children[1].text, "Closure")
	T.eq(box.children[2].w, "ContentCard")
	T.eq(box.children[2].p.extraChildrenPermanent[1].meta.class, "aom-closure-body")
	T.eq(box.children[2].p.title, nil, "no second title")
	local got = flat(tree)
	T.eq(got.texts[1], "Closure")
	T.truthy(got.texts[3]:find("2,000,000", 1, true))
	got.buttons[1].onClick()
	got = flat(render("AoM_IndustryClosure", { entityId = 100 }))
	-- confirm
	got.buttons[1].onClick()
	T.eq(#w.sent, 0, "sent after the click, not in it")
	for _, j in ipairs(R.joins) do j() end
	T.eq(#w.sent, 1)
	T.eq(w.sent[1].name, EV_CLOSE); T.eq(w.sent[1].id, ID); T.eq(w.sent[1].p.industry, 100)
	-- the feature off: the card is empty
	w.modParams = { industry_closure = 1 }
	R.states = {}
	render("AoM_IndustryClosure", { entityId = 100 })
	for _, m in ipairs(R.mounts) do m() end
	T.eq(#flat(render("AoM_IndustryClosure", { entityId = 100 })).buttons, 0)
end)

T.test("strings: every card label has ja and en", function()
	for k, v in pairs(f.strings) do
		T.truthy(type(v.ja) == "string" and v.ja ~= "" and type(v.en) == "string" and v.en ~= "", k)
	end
end)

------------------------------------------------------------------------
-- the attraction's cooldown (D-20261117-10)
------------------------------------------------------------------------

local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"
-- vanilla's marketing permit: 5 * 4 * 365.25 game seconds
local LEN = 7305000
local EN = {
	year = { "{1} Year", "{1} Years" }, month = { "{1} Month", "{1} Months" }, day = { "{1} Day", "{1} Days" }, less = "less",
}

T.test("cooldown: x1 is vanilla's marketing permit (5 default years), 0 none, x0.5 and x2", function()
	T.eq(cooldown.length(1), LEN)
	-- 5 years at the default calendar speed (a day 4000 ms, 365.25 a year)
	T.eq(cooldown.length(1), 5 * 365.25 * 4000)
	T.eq(cooldown.length(0), 0)
	T.eq(cooldown.length(0.5), LEN / 2)
	T.eq(cooldown.length(2), 2 * LEN)
	-- unreadable or below 0: x1
	T.eq(cooldown.length(nil), LEN); T.eq(cooldown.length(-1), LEN); T.eq(cooldown.length(0 / 0), LEN)
	-- the setting: none, x0.5, x1 (the default), x2
	local p = f.params[3]
	T.eq(p.key, "attract_cooldown")
	T.eq(#p.values, 4)
	T.eq(p.values[1].value, 0); T.eq(p.values[2].value, 0.5); T.eq(p.values[3].value, 1); T.eq(p.values[4].value, 2)
	T.eq(p.values[p.default].value, 1)
end)

T.test("cooldown: remaining from the last attraction built; none without a record or game time", function()
	T.eq(cooldown.remaining(nil, 5000, 1), 0, "an old save: no record, no wait")
	T.eq(cooldown.remaining(1000, nil, 1), 0, "no game time: cannot be told")
	T.eq(cooldown.remaining(0, 1000, 1), LEN - 1000, "a record at game time 0 counts")
	T.eq(cooldown.remaining(1000, 1000 + LEN - 1, 1), 1)
	T.eq(cooldown.remaining(1000, 1000 + LEN, 1), 0)
	T.eq(cooldown.remaining(1000, 1001, 0), 0, "setting none")
	-- a game time before the record: no more than the whole wait
	T.eq(cooldown.remaining(9000000, 0, 1), LEN)
	T.near(cooldown.elapsed(LEN / 4, 1), 0.75)
	T.eq(cooldown.elapsed(0, 0), 1)
end)

T.test("cooldown: the text as vanilla writes a waiting tool (years, months, days; zeros left out)", function()
	-- the default calendar: a day 4000 ms, a year 1461000, a month a twelfth
	local sp = cooldown.spans(4000, function(m) return m * 365.25 end, function(m) return m * 365.25 / 12 end, 1461000)
	T.eq(sp.year, 1461000); T.eq(sp.month, 121750); T.eq(sp.day, 4000)
	T.eq(cooldown.format(LEN, sp, EN), "5 Years")
	T.eq(cooldown.format(4 * 1461000 + 11 * 121750 + 3 * 4000, sp, EN), "4 Years 11 Months 3 Days")
	T.eq(cooldown.format(1461000 + 4000, sp, EN), "1 Year 1 Day")
	T.eq(cooldown.format(121750, sp, EN), "1 Month")
	T.eq(cooldown.format(3999, sp, EN), "less")
	-- a calendar twice as slow: the same game time is half the years, as
	-- vanilla's formatDurationWithCurrentCalenderSpeed counts it
	local slow = cooldown.spans(8000, function(m) return m * 365.25 end, nil, 1461000)
	T.eq(cooldown.format(LEN, slow, EN), "2 Years 6 Months")
	-- a stopped calendar (0) or none readable: the default year
	local def = cooldown.spans(0, nil, nil, 1461000)
	T.eq(def.year, 1461000); T.eq(def.day, 4000)
	T.eq(cooldown.format(LEN, cooldown.spans(nil, nil, nil, nil), EN), "5 Years")
	-- the feature's ja words
	local t = f.strings
	local ja = { year = { t.dur_year.ja, t.dur_years.ja }, month = { t.dur_month.ja, t.dur_months.ja }, day = { t.dur_day.ja, t.dur_days.ja }, less = t.dur_less.ja }
	T.eq(panel.fill(t.cooldown.ja, cooldown.format(4 * 1461000 + 11 * 121750 + 3 * 4000, sp, ja)), "クールダウン： 4 年 11 ヶ月 3 日")
end)

-- one attraction built at game time `at`; w.gameTime stays there
local function attracted(opts, at)
	local w = game(opts)
	w.gameTime = at or 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted")
	return w
end

T.test("cooldown: starts when one is built, one for the whole map, refused in the game script", function()
	local w = attracted(nil, 1000)
	T.eq(slice(w).attracted_at, 1000)
	T.eq(#w.kinds("journal"), 1)
	-- another town (the wait is the map's, as vanilla's permit is the
	-- company's): refused, nothing sent, nothing billed
	w.add(60, "TOWN", {})
	local builds = #w.builds
	w.gameTime = 1000 + LEN - 1
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.eq(#w.builds, builds, "no spawn sent while waiting")
	T.eq(#w.kinds("journal"), 1, "nothing billed")
	T.eq(slice(w).last.r, "cooldown")
	T.eq(slice(w).attracted_at, 1000, "a refusal does not restart the wait")
	T.eq(w.logsWith("cooldown, 1 game ms left of 7305000, nothing sent or billed"), 1)
	-- the month summary counts it apart from the failures (the mock's
	-- month is 100 ms, so this is a later month than the attraction's)
	local v = slice(w).month_summary.v
	T.eq(v.cooldown, 1); T.eq(v.failed, 0); T.eq(v.attracted, 0)
	-- the result card says why
	T.truthy(w.gui(EV_RESULT, { kind = "attract", entity = 60 }).text:find("cooldown", 1, true))
	-- the wait over: it goes ahead and starts a new wait
	w.gameTime = 1000 + LEN
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted")
	T.eq(#w.kinds("journal"), 2)
	T.eq(slice(w).attracted_at, 1000 + LEN)
end)

T.test("cooldown: a second request queued behind the first is refused once the first is built", function()
	local w = game()
	w.gameTime = 500
	w.add(60, "TOWN", {})
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.event(EV_ATTRACT, { town = 60, type = "farm" })
	w.tick(); w.tick(); w.tick()
	T.eq(#w.kinds("journal"), 1)
	T.eq(slice(w).recent[1].r, "attracted"); T.eq(slice(w).recent[2].r, "cooldown")
end)

T.test("cooldown: not started by a failed attraction (no place, no money, nothing built, not a town)", function()
	local w = game({ spawnFails = true })
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(slice(w).last.r, "noplace"); T.eq(slice(w).attracted_at, nil)
	w = game({ balance = 10 })
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(slice(w).last.r, "poor"); T.eq(slice(w).attracted_at, nil)
	w = game({ buildWorks = false })
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	now = now + 31
	w.tick()
	T.eq(slice(w).last.r, "failed"); T.eq(slice(w).attracted_at, nil)
	w.event(EV_ATTRACT, { town = 100, type = "farm" })
	w.tick()
	T.eq(slice(w).attracted_at, nil)
	-- and the next one goes ahead at once
	w.buildWorks = true
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted")
end)

T.test("cooldown: no game time when it is built - no wait, and the log says so", function()
	local w = game()
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local gt = w.components[0]
	w.components[0] = {}
	w.tick()
	T.eq(slice(w).last.r, "attracted"); T.eq(slice(w).attracted_at, nil)
	T.eq(w.logsWith("game time unreadable, the cooldown does not start"), 1)
	w.components[0] = gt
	-- the quote without the game script's state: no wait
	local ok = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
	T.eq(ok.waitMs, nil)
end)

T.test("cooldown: the quote without a readable game state shows no wait", function()
	local w = attracted(nil, 1000)
	w.state.data = nil
	local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
	T.eq(q.ok, true); T.eq(q.waitMs, nil)
end)

T.test("cooldown: closures never wait", function()
	local w = attracted(nil, 1000)
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "closed")
	local q = w.gui(EV_QUOTE_CLOSE, { industry = 1000 })
	T.eq(q.waitMs, nil); T.eq(q.waitText, nil)
end)

T.test("cooldown: setting none - the next attraction at once; x0.5 - half the wait", function()
	local w = attracted({ modParams = { industry_closure__attract_cooldown = 1 } }, 1000)
	w.add(60, "TOWN", {})
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted")
	T.eq(w.gui(EV_QUOTE_TOOL, { town = 60, type = "farm" }).waitMs, nil)
	w = attracted({ modParams = { industry_closure__attract_cooldown = 2 } }, 1000)
	w.add(60, "TOWN", {})
	w.gameTime = 1000 + LEN / 2 - 1
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.eq(slice(w).last.r, "cooldown")
	w.gameTime = 1000 + LEN / 2
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted")
end)

T.test("cooldown: an old save (no record, a month summary without the count) attracts and counts", function()
	local w = game()
	w.gameTime = 250
	w.state.data = w.state.data or { core = {}, f = {}, v = {} }
	-- the mock's month is 100 ms: month 2, as written before the wait
	w.state.data.f.industry_closure = { seq = 3, month_summary = { month = 2, v = { closed = 1, attracted = 0, close_cost = 5, attract_cost = 0, failed = 0 } } }
	w.state.data.v.industry_closure = 1
	T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }).waitMs, nil, "no wait shown")
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "attracted"); T.eq(slice(w).attracted_at, 250)
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local v = slice(w).month_summary.v
	T.eq(v.cooldown, 1, "counted from nothing"); T.eq(v.attracted, 1); T.eq(v.closed, 1)
end)

T.test("cooldown: kept when the feature is switched off and on again", function()
	local w = attracted(nil, 1000)
	-- a request waiting when it goes off: dropped, the record kept
	w.event(EV_CLOSE, { industry = 100 })
	T.eq(#slice(w).queue, 1)
	w.modParams = { industry_closure = 1 }
	w.tick()
	T.eq(slice(w).attracted_at, 1000)
	T.eq(slice(w).queue, nil)
	w.modParams = {}
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(slice(w).last.r, "cooldown")
end)

T.test("card: closure while an upgrade rebuild of it waits - greyed, the rebuild in its tooltip (with the money short, both)", function()
	local w = game({ names = { "industry_closure", "industry_upgrades" } })
	w.state.data = w.state.data or { core = {}, f = {}, v = {} }
	w.state.data.f.industry_upgrades = { emissionFactors = {}, known = {}, jobs = { ["200"] = { step = 1, from = 0, seed = 1, cost = 0, name = "Coal mine", industry = 100 } } }
	w.state.data.v.industry_upgrades = 1
	-- the card says so first: greyed, the rebuild in its tooltip; with the
	-- money short too, both (D-20261117-45)
	local q = w.gui(EV_QUOTE_CLOSE, { industry = 100 })
	T.eq(q.upgrading, true)
	local got = flat(panel.closure(builtin(), q, { step = "idle" }, {}))
	T.eq(got.buttons[1].meta.enabled, false)
	T.eq(got.buttons[1].meta.tooltip, q.t.rebuilding)
	q.enough, q.shortText = false, "9"
	got = flat(panel.closure(builtin(), q, { step = "idle" }, {}))
	-- (the bullet of the player's language: English here, "- ")
	T.eq(got.buttons[1].meta.tooltip, "- " .. q.t.rebuilding .. "\n- " .. panel.fill(q.t.poor, "9"))
	w.state.data.f.industry_upgrades.jobs = {}
	T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }).upgrading, nil, "no job: no reason")
end)

-- the town card's recipe on a world, with a react that keeps its states
-- panel.css.lua's rules by selector (base's colours unreadable: the base theme's)
local function panelCss()
	local env = setmetatable({}, { __index = _G })
	local rules = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
		end
		error("stylesheet requires " .. tostring(name))
	end
	assert(loadfile(T.root .. "/content/features/industry_closure/panel.css.lua", "t", env))()
	env.data()
	return rules
end

T.test("css: the closure card's classes have rules; the paying button stretches; no tile rules left", function()
	local rules = panelCss()
	local function rule(class)
		for sel, props in pairs(rules) do
			for part in sel:gmatch("[^,]+") do
				if part:match("!" .. class:gsub("%-", "%%-") .. "$") then return props end
			end
		end
		return nil
	end
	T.eq(rule("aom-pay-button").gravity[1], -1); T.eq(rule("aom-pay-button").gravity[2], 0)
	T.eq(rule("aom-closure-lines").innerSpacing[2], 6)
	T.eq(rule("aom-closure-buttons").innerSpacing[1], 8, "the confirm row's gap as before")
	for sel in pairs(rules) do T.eq(sel:find("aom-attract", 1, true), nil, sel) end
end)

------------------------------------------------------------------------
-- the attraction tool in the build menu's perks (D-20261118-11)
------------------------------------------------------------------------

do
	local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
	local TOOL = "hummer_age_of_mobility::/features/industry_closure/attract_tool.script"
	local NOTICE = "hummer_age_of_mobility::/features/industry_closure/notice.script"
	local DIR = T.root .. "/content/features/industry_closure/"

	local function read(path)
		local file = io.open(path, "rb")
		if not file then return nil end
		local src = file:read("*a")
		file:close()
		return src
	end

	-- a res file's data() with _ and resolve as the game gives them
	local function res(rel)
		local env = setmetatable({ _ = function(k) return k end, resolve = function(x) return "R:" .. x end }, { __index = _G })
		assert(loadfile(DIR .. rel, "t", env))()
		return env.data()
	end

	-- the GUI around the tool: base's react, builtin (node ids), the
	-- selector helper, the cursors, the step state; the GUI clock
	local function gui(w)
		local B = T.mock.builtin()
		local R = { joins = {}, recipes = {}, steps = {} }
		R.RegisterRecipe = function(name, fn)
			R.recipes[name] = fn
			return name
		end
		R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
		R.runJoins = function()
			local js = R.joins
			R.joins = {}
			for _, j in ipairs(js) do j() end
		end
		-- the steps a render registered (react.onStep), run as one frame's
		R.onStep = function(fn) R.steps[#R.steps + 1] = fn end
		R.runSteps = function()
			for _, fn in ipairs(R.steps) do fn() end
		end
		local helper = {}
		w.modules["/gui/main/react.lua"] = R
		w.modules["/gui/main/builtin.lua"] = B.b
		w.modules["/gui/construction/construction_react_util.tl"] = {
			RegisterCustomSelectorBasedActionRecipe = function(name, outer)
				helper.name, helper.outer = name, outer
				return { recipe = name }
			end,
		}
		w.modules["/gui/main/gui_react_util.tl"] = { getMouseCursorInteger = function(n) return n == "Prospection" and 17 or 0 end }
		-- as base's: the function runs in the render (old) and in every step
		w.modules["/gui/main/engine_react_util.tl"] = { useStepState = function(fn)
			R.onStep(function() fn() end)
			return { old = function() return fn() end }
		end }
		w.clock = 100
		api.util.getApplicationTime = function() return w.clock end
		api.gui = {
			fireGuiScriptEvent = function(_id, name, p) return w.gui(name, p) end,
		}
		api.type.ComponentType.TOWN = "TOWN"
		local tool = T.mock.useFn(TOOL .. "@_self")
		tool._reset()
		guard.reset()
		return tool, R, B, helper
	end

	local function texts(lines)
		local out = {}
		for _, l in ipairs(lines or {}) do out[#out + 1] = l.kind .. ":" .. l.text end
		return out
	end

	T.test("slots: the climate's types with a construction of their own, in the build menu's order, then by name", function()
		local w = game({ placement = { coal_mine = {}, farm = {}, oil_well = {} } })
		local list, over = A.slots(world.types(), world.typeInfos())
		T.eq(over, 0)
		-- oil_well has no construction: no slot; by name without a menu order
		T.eq(#list, 2); T.eq(list[1].tag, "coal_mine"); T.eq(list[2].tag, "farm")
		T.eq(list[1].name, "Coal mine"); T.eq(list[1].icon, "ui/construction/industry/coal_mine@2x.tga")
		-- the build menu's order first (the farm before the coal mine), none last
		RES[FARM].menuCategory = { categories = T.mock.userdata({ { category = "industries", order = 10 } }) }
		RES[COAL].menuCategory = { categories = { { category = "industries", order = 20 } } }
		local ok, err = pcall(function()
			world._resetNames()
			list = A.slots(world.types(), world.typeInfos())
			T.eq(list[1].tag, "farm"); T.eq(list[1].order, 10); T.eq(list[2].tag, "coal_mine")
			RES[COAL].menuCategory = nil
			world._resetNames()
			list = A.slots(world.types(), world.typeInfos())
			T.eq(list[1].tag, "farm"); T.eq(list[2].tag, "coal_mine", "without an order: after those with one")
		end)
		RES[FARM].menuCategory, RES[COAL].menuCategory = nil, nil
		T.truthy(ok, tostring(err))
		T.truthy(w ~= nil)
	end)

	T.test("slots: a type's years are the union of its constructions'; at most 40 slots, the rest counted", function()
		T.eq(A.availability({ { from = 1920, to = 1950 }, { from = 1900, to = 1980 } }).yearFrom, 1900)
		T.eq(A.availability({ { from = 1920, to = 1950 }, { from = 1900, to = 1980 } }).yearTo, 1980)
		T.eq(A.availability({ { from = 0, to = 1950 }, { from = 1900, to = 0 } }).yearFrom, 0)
		T.eq(A.availability({ { from = 0, to = 1950 }, { from = 1900, to = 0 } }).yearTo, 0, "0 = no bound wins")
		T.eq(A.availability({}).yearFrom, 0); T.eq(A.availability(nil).yearTo, 0)
		local types, infos = {}, {}
		for i = 1, 45 do
			local tag = string.format("t%02d", i)
			types[#types + 1] = tag
			infos[tag] = { { id = i, name = "Type " .. tag, from = 0, to = 0 } }
		end
		local list, over = A.slots(types, infos)
		T.eq(#list, A.SLOTS); T.eq(over, 5)
		T.eq(A.SLOTS, 40)
		-- odd input: nothing, no error
		list, over = A.slots(nil, nil)
		T.eq(#list, 0); T.eq(over, 0)
		list = A.slots({ "a", "b", "c" }, { a = {}, b = "x", c = { { id = 1 } } })
		T.eq(#list, 1); T.eq(list[1].name, "c", "no name: the tag")
	end)

	T.test("slots: two constructions of one type, a broken resource, the strawberry farm", function()
		local saved = {}
		for k, v in pairs(RES) do saved[k] = v end
		local ok, err = pcall(function()
			RES["industry/coal_mine_old.con"] = { id = 9, placementTag = "coal_mine", isIndustry = true, availability = { yearFrom = 1850, yearTo = 1950 },
				description = { name = "Old coal mine", icon = "old.tga" } }
			RES["industry/broken.con"] = setmetatable({ id = 10 }, { __index = function(_, k) if k ~= "id" then error("unreadable " .. k) end end })
			RES["industry/strawberry_farm.con"] = { id = 8, isIndustry = true, description = { name = "Strawberry farm", icon = "s.tga" } }
			game()
			local list = A.slots(world.types(), world.typeInfos())
			T.eq(#list, 2)
			local coal = list[1]
			-- the first construction by id names it and gives its pictures;
			-- the years run across both
			T.eq(coal.name, "Coal mine"); T.eq(coal.years.yearFrom, 0); T.eq(coal.years.yearTo, 0)
			for _, e in ipairs(list) do T.truthy(e.name ~= "Strawberry farm", "no strawberry farm") end
		end)
		for k in pairs(RES) do RES[k] = nil end
		for k, v in pairs(saved) do RES[k] = v end
		T.truthy(ok, tostring(err))
	end)

	-- D-20261119-07: raw industries in vanilla's Prospecting tab, processing
	-- works in the Industry attraction tab
	T.test("tabs: no input cargo is raw (Prospecting), any input is processing (Industry attraction)", function()
		T.eq(A.RAW_CATEGORY, "prospections", "vanilla's own category (category_prospections.res)")
		T.truthy(A.RAW_CATEGORY ~= A.CATEGORY)
		T.eq(A.isRaw({}), true); T.eq(A.isRaw({}, true), true)
		T.eq(A.isRaw({ { name = "Iron ore" } }), false)
		-- a stock list not read tells nothing: kept with the processing works
		T.eq(A.isRaw({}, false), false); T.eq(A.isRaw(nil), false); T.eq(A.isRaw("x"), false)
		T.eq(A.categoryOf({ raw = true }), "prospections")
		T.eq(A.categoryOf({ raw = false }), A.CATEGORY)
		T.eq(A.categoryOf({}), A.CATEGORY); T.eq(A.categoryOf(nil), A.CATEGORY)
		local list = A.slots({ "mine", "mill" }, {
			mine = { { id = 1, name = "Mine", ins = {}, outs = { { name = "Ore" } } } },
			mill = { { id = 2, name = "Mill", ins = { { name = "Ore" } }, outs = { { name = "Steel" } } } },
		})
		local by = {}
		for _, e in ipairs(list) do by[e.tag] = e end
		T.eq(by.mine.raw, true); T.eq(by.mill.raw, false)
		T.eq(A.definition("r", 1, by.mine, {}, {}, "TOWN").menuCategory.categories[1].category, "prospections")
		T.eq(A.definition("r", 2, by.mill, {}, {}, "TOWN").menuCategory.categories[1].category, "hummer_aom_attraction")
		-- another mod's works whose stock list could not be read
		list = A.slots({ "odd" }, { odd = { { id = 3, name = "Odd works", ins = {}, outs = {}, stocksRead = false } } })
		T.eq(list[1].raw, false); T.eq(A.categoryOf(list[1]), A.CATEGORY)
	end)

	-- the game resolves a path without "::" in this mod's own namespace
	-- (module 'hummer_age_of_mobility::/gui/main/...' not found) and the tool
	-- then ran without its cursor and step state; the mock strips "::", so
	-- the paths are checked as asked
	T.test("tool: base modules are asked with the leading :: (cursor and step state loaded)", function()
		local w = game()
		local ok, err = pcall(function()
			gui(w)
			local asked = {}
			for _, p in ipairs(w.required) do
				T.eq(p:sub(1, 3), "::/", "asked as " .. tostring(p))
				asked[p] = true
			end
			T.truthy(asked["::/gui/main/gui_react_util.tl"], "gui_react_util asked")
			T.truthy(asked["::/gui/main/engine_react_util.tl"], "engine_react_util asked")
			T.truthy(asked["::/gui/construction/construction_react_util.tl"], "construction_react_util asked")
		end)
		T.truthy(ok, tostring(err))
	end)

	T.test("tabs: every slot's item in exactly one tab, raw ones in Prospecting, the order running on across both", function()
		local w = game()
		local ok, err = pcall(function()
			local tool = gui(w)
			local list = A.slots(world.types(), world.typeInfos())
			T.truthy(#list >= 2, "types in the mock world")
			local seen, counts, orders = {}, {}, {}
			for i, e in ipairs(list) do
				T.eq(tool.isDisabled("r" .. i, {}, { slot = i }), false)
				local d = tool.getDefinition("r" .. i, {}, { slot = i })
				local cats = d.menuCategory.categories
				T.eq(#cats, 1, e.tag .. ": one tab")
				local c = cats[1].category
				T.eq(c, e.raw and "prospections" or "hummer_aom_attraction", e.tag)
				T.eq(e.raw, #e.ins == 0, e.tag .. ": raw = no input cargo")
				T.eq(seen[e.tag], nil, e.tag .. " listed once")
				seen[e.tag] = c
				counts[c] = (counts[c] or 0) + 1
				T.eq(orders[cats[1].order], nil, "order " .. cats[1].order .. " used once")
				orders[cats[1].order] = true
			end
			T.eq(seen.coal_mine, "prospections"); T.eq(seen.farm, "hummer_aom_attraction", "the mock farm takes fertilizer")
			T.truthy((counts.prospections or 0) >= 1 and (counts.hummer_aom_attraction or 0) >= 1)
		end)
		T.truthy(ok, tostring(err))
	end)

	T.test("definitions: one item per slot in the perks tab, the type's pictures, years, cargo and wait; empty slots hidden", function()
		local w = game()
		RES[FARM].availability = { yearFrom = 1920, yearTo = 1980 }
		RES[FARM].description.lockedIcon = "farm_locked@2x.tga"
		RES[FARM].description.previewIcon = "farm_preview@2x.tga"
		local ok, err = pcall(function()
			local tool, _, _, helper = gui(w)
			T.eq(helper.name, "AoM_AttractTool")
			T.eq(tool.isDisabled("r1", {}, { slot = 1 }), false)
			T.eq(tool.isDisabled("r2", {}, { slot = 2 }), false)
			T.eq(tool.isDisabled("r3", {}, { slot = 3 }), true, "two types: slot 3 hidden")
			T.eq(tool.isDisabled("r", {}, nil), true)
			local d = tool.getDefinition("slots/attract_02.res", {}, { slot = 2 })
			T.eq(d.resName, "slots/attract_02.res")
			T.eq(d.name, "Attract Industry: Farm")
			T.eq(d.icon.icon, "ui/construction/industry/farm@2x.tga"); T.eq(d.icon.lockedIcon, "farm_locked@2x.tga")
			T.eq(d.previewIcon.icon, "farm_preview@2x.tga")
			T.eq(d.availability.yearFrom, 1920); T.eq(d.availability.yearTo, 1980)
			T.eq(d.action, "ACTION_CUSTOM")
			T.eq(d.hudIcons.componentTypes[1], "TOWN"); T.eq(d.hudIcons.showTownBorders, true)
			T.eq(d.menuCategory.categories[1].category, "hummer_aom_attraction"); T.eq(d.menuCategory.categories[1].order, 1002)
			T.eq(d.customAction.recipe.recipe, "AoM_AttractTool"); T.eq(d.customAction.customParam.tag, "farm")
			T.eq(d.metadata, nil, "no company metadata: not a rank reward")
			-- the text: what, cargo in -> out, the wait, no bill on a failure
			local lines = {}
			for l in (d.description .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = l end
			T.eq(lines[1], "Attracts the industry \"Farm\" near a town. The game picks the spot.")
			T.eq(lines[2], "Fertilizer → Grain")
			T.truthy(lines[3]:find("^Cooldown: %d+ Years"), lines[3])
			T.eq(lines[4], "Nothing is billed if no place is found.")
			-- a raw producer: the output only; no picture of its own: vanilla's placeholder
			local saved = RES[COAL].description
			RES[COAL].description = { name = "Coal mine" }
			world._resetNames()
			tool._reset()
			d = tool.getDefinition("r1", {}, { slot = 1 })
			RES[COAL].description = saved
			T.truthy(d.description:find("\n→ Coal\n", 1, true), d.description)
			T.eq(d.icon.icon, A.FALLBACK_ICON); T.eq(d.previewIcon.icon, A.FALLBACK_ICON)
			-- a raw industry goes in vanilla's Prospecting tab (D-20261119-07),
			-- the same tool and order as the processing works'
			T.eq(d.menuCategory.categories[1].category, "prospections"); T.eq(d.menuCategory.categories[1].order, 1001)
			T.eq(d.customAction.recipe.recipe, "AoM_AttractTool"); T.eq(d.customAction.customParam.tag, "coal_mine")
			T.eq(d.metadata, nil, "no company metadata: not a rank reward")
			-- the setting "none": no wait line
			w.modParams = { industry_closure__attract_cooldown = 1 }
			d = tool.getDefinition("r1", {}, { slot = 1 })
			T.eq(d.description:find("Cooldown", 1, true), nil)
			-- off, or the map editor: every slot hidden
			w.modParams = { industry_closure = 1 }
			T.eq(tool.isDisabled("r1", {}, { slot = 1 }), true)
			w.modParams = {}
			local real = api.engine.config.getModParams
			api.engine.config.getModParams = function() local t = real(); t[""] = { isMapEditor = true }; return t end
			T.eq(tool.isDisabled("r1", {}, { slot = 1 }), true)
			api.engine.config.getModParams = real
			-- the params unreadable: the feature's default (on), no error
			w.paramsFail = true
			T.eq(tool.isDisabled("r1", {}, { slot = 1 }), false, "unreadable params: the feature's default (on)")
			w.paramsFail = false
		end)
		RES[FARM].availability = {}
		RES[FARM].description.lockedIcon, RES[FARM].description.previewIcon = nil, nil
		T.truthy(ok, tostring(err))
	end)

	T.test("resources: 40 slot files as the generator writes them, the tab between prospecting and mechanics, no town card", function()
		for i = 1, A.SLOTS do
			local src = read(DIR .. "slots/" .. A.resFile(i))
			T.eq(src, A.resSource(i), A.resFile(i) .. " (luajit tools/attract_slots.lua)")
			local r = res("slots/" .. A.resFile(i))
			T.eq(r.type, "construction_tool")
			T.eq(r.data.getDefinitionFn.params.slot, i); T.eq(r.data.isDisabledFn.params.slot, i)
			T.eq(r.data.getDefinitionFn.fileName, TOOL .. "@getDefinition")
		end
		T.eq(read(DIR .. "slots/" .. A.resFile(A.SLOTS + 1)), nil, "no slot beyond")
		local c = res("attract_category.res.lua")
		T.eq(c.type, "menu_category")
		T.eq(c.data.menu, "PERKS"); T.eq(c.data.category, A.CATEGORY)
		T.eq(c.data.order, A.CATEGORY_ORDER); T.truthy(c.data.order > 1000 and c.data.order < 10000, "between prospecting and mechanics")
		T.eq(c.data.name, registry.stringKey("industry_closure", "attract_title"))
		T.eq(c.data.icon, "R:attract_category.tga")
		-- vanilla's category icons: 48x48, 8 bit grey, uncompressed
		local tga = read(DIR .. "attract_category@2x.tga")
		T.eq(tga:byte(3), 3); T.eq(tga:byte(13) + 256 * tga:byte(14), 48); T.eq(tga:byte(15) + 256 * tga:byte(16), 48); T.eq(tga:byte(17), 8)
		local n = res("notice.res.lua")
		T.eq(n.type, "notification"); T.eq(n.data.label, registry.stringKey("industry_closure", "notice_label"))
		T.eq(n.data.initiallyIgnoredType, false)
		-- the town window's card is gone
		T.eq(read(DIR .. "town.res.lua"), nil)
		T.eq(read(DIR .. "panel.script.lua"):find("TownEowExtensionPoint", 1, true), nil)
		-- every tool's script reference is a file
		T.truthy(read(T.root .. "/content/features/industry_closure/attract_tool.script.lua") ~= nil)
	end)

	T.test("quote_tool: the cost, the town's and the type's names; no town: the cost only", function()
		local w = game()
		local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
		T.eq(q.ok, true); T.eq(q.town, "e50"); T.eq(q.typeName, "Farm"); T.eq(q.cost, 500000)
		T.eq(#q.reasons, 0); T.eq(q.seq, 0); T.eq(q.last, nil)
		q = w.gui(EV_QUOTE_TOOL, { type = "farm" })
		T.eq(q.ok, false); T.eq(q.town, nil); T.eq(q.costText, "500,000")
		T.eq(texts(A.lines(q, "none"))[1], "info:" .. q.t.tip_choose)
		T.eq(texts(A.lines(q, "none"))[2], "info:Cost: 500,000")
		-- a coal mine entity is no town; an unknown type, no type
		q = w.gui(EV_QUOTE_TOOL, { town = 100, type = "farm" })
		T.eq(q.ok, false); T.eq(q.town, nil)
		q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "oil_well" })
		T.eq(q.ok, false); T.eq(q.reasons[1], q.t.tip_failed)
		q = w.gui(EV_QUOTE_TOOL, { town = 50 })
		T.eq(q.ok, false); T.eq(q.reasons[1], q.t.tip_failed)
		q = w.gui(EV_QUOTE_TOOL, nil)
		T.eq(q.ok, false)
	end)

	T.test("quote_tool: every reason at once, one a line in red with the cost red (year, wait, money, one on its way)", function()
		RES[FARM].availability = { yearFrom = 1920, yearTo = 0 }
		local ok, err = pcall(function()
			local w = game({ year = 1930 })
			w.gameTime = 1000
			w.event(EV_ATTRACT, { town = 50, type = "farm" })
			w.tick(); w.tick()
			T.eq(slice(w).last.r, "attracted")
			w.year = 1910
			w.balance = 10
			w.add(60, "TOWN", {})
			w.event(EV_ATTRACT, { town = 60, type = "farm" })
			local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
			T.eq(q.ok, false)
			T.eq(#q.reasons, 4)
			T.eq(q.reasons[1], "Farm cannot be built this year")
			T.truthy(q.reasons[2]:find("^Cooldown: "), q.reasons[2])
			T.eq(q.reasons[3], "499,990 short of money")
			T.eq(q.reasons[4], q.t.tip_pending)
			T.eq(q.pending, true)
			local got = texts(A.lines(q, "hover"))
			T.eq(#got, 5)
			for i = 1, 4 do T.eq(got[i], "bad:" .. q.reasons[i]) end
			T.eq(got[5], "bad:Cost: 500,000")
			-- the first click's lines are the same reasons (it cannot be armed)
			T.eq(table.concat(texts(A.lines(q, "armed")), "|"), table.concat(got, "|"))
			-- the seq and the newest attraction, for the tool to see its outcome
			T.eq(q.seq, 1); T.eq(q.last.r, "attracted"); T.eq(q.last.e, 50); T.eq(q.last.n, 1)
		end)
		RES[FARM].availability = {}
		T.truthy(ok, tostring(err))
	end)

	T.test("tool: hover lines, first click picks, the same town within 5 s attracts; sent after the click", function()
		local w = game()
		local tool, R, B = gui(w)
		local aborted = 0
		local params = { customParam = { tag = "farm", slot = 2 }, abort = function() aborted = aborted + 1 end }
		local h = tool._onHover(params, 50)
		T.eq(h.mouseCursor, 17, "vanilla's prospection cursor")
		T.eq(h.param.recipe, tool._Tooltip)
		local p = h.param.param
		T.eq(p.town, 50); T.eq(p.tag, "farm")
		T.eq(table.concat(texts(p.hover), "|"), "good:Attract Farm near e50|note:Click to select, click again to attract|info:Cost: 500,000")
		T.eq(texts(p.armed)[1], "good:Click again to attract Farm near e50")
		T.eq(texts(p.armed)[2], "note:The game picks the spot near the town. Nothing is billed if it cannot be placed.")
		-- off the towns, and over an industry: choose a town
		T.eq(texts(tool._onHover(params, nil).param.param.hover)[1], "info:Select Town to Attract the Industry")
		T.eq(texts(tool._onHover(params, 100).param.param.hover)[1], "info:Select Town to Attract the Industry")
		-- the tooltip: the hover's lines until the first click, then the armed ones
		local tip = R.recipes[tool._Tooltip]
		local before = B.made
		local node = tip(p)
		local tree = B.tree(node)
		T.eq(tree.children[1].text, "Attract Farm near e50"); T.eq(tree.children[1].meta.class, "font-scale-body, success")
		T.eq(tree.children[2].meta.class, "font-scale-annotation, aom-note")
		T.eq(tree.children[3].meta.class, "font-scale-body, information")
		T.eq(#B.outside(node), 0, "no node outside the tree")
		T.eq(B.made - before, 4)
		-- first click: picked, nothing sent
		tool._onSelect(params, 50)
		T.eq(tool._st.arm.town, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 0)
		T.eq(B.tree(tip(p)).children[1].text, "Click again to attract Farm near e50", "the tooltip turns at once")
		-- second click within 5 s: sent from enqueueJoin, not in the click
		w.clock = w.clock + 5
		tool._onSelect(params, 50)
		T.eq(tool._st.arm, nil)
		T.eq(#w.kinds("event"), 0, "not in the click")
		R.runJoins()
		local ev = w.kinds("event")
		T.eq(#ev, 1); T.eq(ev[1].id, ID); T.eq(ev[1].name, EV_ATTRACT); T.eq(ev[1].p.town, 50); T.eq(ev[1].p.type, "farm")
		w.event(ev[1].name, ev[1].p)
		-- on its way: the hover says so, a click does nothing
		h = tool._onHover(params, 50)
		T.eq(texts(h.param.param.hover)[1], "bad:An attraction is being processed")
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 1)
		-- built: the next hover closes the tool (the wait begins)
		w.tick(); w.tick()
		T.eq(slice(w).last.r, "attracted")
		w.clock = w.clock + 1
		tool._onHover(params, 50)
		R.runJoins()
		T.eq(aborted, 1)
		T.eq(tool._st.sent, nil)
		tool._onHover(params, 50)
		R.runJoins()
		T.eq(aborted, 1, "once")
	end)

	T.test("tool: another town forgets the first click, so does the time running out; a refused click arms nothing", function()
		local w = game()
		w.add(60, "TOWN", {})
		local tool, R = gui(w)
		local params = { customParam = { tag = "farm" }, abort = function() end }
		local function sent() R.runJoins(); return #w.kinds("event") end
		-- another town between the clicks
		tool._onSelect(params, 50)
		tool._onHover(params, 60)
		T.eq(tool._st.arm, nil, "another town forgets it")
		tool._onSelect(params, 60)
		T.eq(sent(), 0, "the first click on 60")
		-- a click on another town arms that one instead
		tool._onSelect(params, 50)
		T.eq(tool._st.arm.town, 50); T.eq(sent(), 0)
		-- off the towns in between: kept
		tool._onHover(params, nil)
		T.eq(tool._st.arm.town, 50)
		-- over 5 s: a first click again
		w.clock = w.clock + 5.01
		tool._onSelect(params, 50)
		T.eq(sent(), 0); T.eq(tool._st.arm.at, w.clock)
		-- the hover forgets an old click too
		w.clock = w.clock + 6
		tool._onHover(params, 50)
		T.eq(tool._st.arm, nil)
		-- another item (tool) of the tab forgets it
		tool._onSelect(params, 50)
		tool._onHover({ customParam = { tag = "coal_mine" } }, 50)
		T.eq(tool._st.arm, nil)
		-- not enough money: refused, nothing armed, nothing sent
		w.balance = 10
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		T.eq(tool._st.arm, nil); T.eq(sent(), 0)
		-- the click asks afresh: money back, two clicks send
		w.balance = 10000000
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		T.eq(sent(), 1)
	end)

	T.test("tool: no place found - the notice says so, the tool stays open; the next town can be tried", function()
		local w = game({ spawnFails = true })
		local tool, R = gui(w)
		local aborted = 0
		local params = { customParam = { tag = "farm" }, abort = function() aborted = aborted + 1 end }
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		R.runJoins()
		local ev = w.kinds("event")[1]
		w.event(ev.name, ev.p)
		w.tick()
		T.eq(slice(w).last.r, "noplace")
		w.clock = w.clock + 1
		tool._onHover(params, 50)
		R.runJoins()
		T.eq(aborted, 0, "stays open")
		T.eq(tool._st.sent, nil)
		local h = tool._onHover(params, 50)
		T.eq(texts(h.param.param.hover)[1], "good:Attract Farm near e50", "pressable again")
	end)

	T.test("tool: one press handed in twice is still the first click; the second must come 0.3 s later", function()
		local w = game()
		local tool, R = gui(w)
		local params = { customParam = { tag = "farm" }, abort = function() end }
		tool._onSelect(params, 50); tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 0, "the same press twice sends nothing")
		w.clock = w.clock + 0.29
		tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 0)
		w.clock = w.clock + 0.02
		tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 1)
	end)

	T.test("tool: right after a send, before the queue shows it, the tool says on its way and refuses another", function()
		local w = game()
		local tool, R = gui(w)
		local params = { customParam = { tag = "farm" }, abort = function() end }
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 1)
		-- the event not delivered yet: the game state has no queue
		local h = tool._onHover(params, 50)
		T.eq(texts(h.param.param.hover)[1], "bad:An attraction is being processed")
		w.clock = w.clock + 1; tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 1, "no second request")
		-- never answered: after 40 s it is no longer waited for
		w.clock = w.clock + 41
		h = tool._onHover(params, 50)
		T.eq(tool._st.sent, nil)
		T.eq(texts(h.param.param.hover)[1], "good:Attract Farm near e50")
	end)

	T.test("tool: left before the outcome and opened again - the new tool is not closed when the old request is built", function()
		local w = game()
		local tool, R = gui(w)
		local closedOld, closedNew = 0, 0
		local old = { customParam = { tag = "farm" }, abort = function() closedOld = closedOld + 1 end }
		tool._onSelect(old, 50); w.clock = w.clock + 1; tool._onSelect(old, 50)
		R.runJoins()
		local ev = w.kinds("event")[1]
		w.event(ev.name, ev.p)
		w.tick(); w.tick()
		T.eq(slice(w).last.r, "attracted")
		-- right click: the old tool gone without a hover; another item opened
		local new = { customParam = { tag = "coal_mine" }, abort = function() closedNew = closedNew + 1 end }
		w.clock = w.clock + 1
		tool._onHover(new, 50)
		R.runJoins()
		T.eq(closedNew, 0); T.eq(closedOld, 0)
		T.eq(tool._st.sent, nil, "the outcome seen, nothing kept")
	end)

	T.test("tool: a closure's result after the send - the attraction's outcome is not waited for past 40 s", function()
		local w = game()
		local tool, R = gui(w)
		local closed = 0
		local params = { customParam = { tag = "farm" }, abort = function() closed = closed + 1 end }
		tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
		R.runJoins()
		-- a closure finishes first and stays the newest result
		w.event(EV_CLOSE, { industry = 100 })
		w.tick(); w.tick()
		T.eq(slice(w).last.k, "close")
		w.clock = w.clock + 1
		tool._onHover(params, 50)
		T.truthy(tool._st.sent ~= nil, "still waited for")
		w.clock = w.clock + 41
		tool._onHover(params, 50)
		R.runJoins()
		T.eq(tool._st.sent, nil); T.eq(closed, 0)
	end)

	T.test("tool: the quote kept half a second while the mouse moves, asked afresh on a click", function()
		local w = game()
		local tool = gui(w)
		local asked = 0
		local real = api.gui.fireGuiScriptEvent
		api.gui.fireGuiScriptEvent = function(id, name, p) asked = asked + 1; return real(id, name, p) end
		local params = { customParam = { tag = "farm" } }
		tool._onHover(params, 50); tool._onHover(params, 50)
		T.eq(asked, 1)
		w.clock = w.clock + 0.6
		tool._onHover(params, 50)
		T.eq(asked, 2)
		tool._onSelect(params, 50)
		T.eq(asked, 3, "a click asks again")
		-- no answer (off): no tooltip, no error
		api.gui.fireGuiScriptEvent = function() return nil end
		w.clock = w.clock + 1
		T.eq(tool._onHover(params, 50), nil)
		tool._onSelect(params, 50)
		-- a raising answer: logged, no tooltip
		api.gui.fireGuiScriptEvent = function() error("API is currently restricted") end
		w.clock = w.clock + 1
		T.eq(tool._onHover(params, 50), nil)
		T.truthy(w.logsWith("industry_closure.quote_tool failed") >= 1)
		api.gui.fireGuiScriptEvent = real
	end)

	T.test("tool: the tooltip's render and step read no clock; the first click's time is looked at from a join", function()
		local w = game()
		local tool, R, B = gui(w)
		local reads = 0
		api.util.getApplicationTime = function() reads = reads + 1; return w.clock end
		local params = { customParam = { tag = "farm" }, abort = function() end }
		local p = tool._onHover(params, 50).param.param
		tool._onSelect(params, 50)
		T.truthy(reads > 0, "the hover and the click read it (main thread)")
		local tip = R.recipes[tool._Tooltip]
		-- the render runs the step state's function too (useStateLazy)
		reads = 0
		T.eq(B.tree(tip(p)).children[1].text, "Click again to attract Farm near e50")
		T.eq(reads, 0, "no clock in the render")
		R.runSteps(); R.runSteps()
		T.eq(reads, 0, "no clock in the step")
		T.eq(#R.joins, 1, "one join at a time, however many steps")
		-- within the time: still armed after the join
		w.clock = w.clock + 5
		R.runJoins()
		T.truthy(reads > 0, "the join reads it")
		T.eq(tool._st.arm.town, 50)
		T.eq(B.tree(tip(p)).children[1].text, "Click again to attract Farm near e50")
		-- the time runs out with the mouse still (no hover): the join drops
		-- the first click, the tooltip turns back on the next frame
		R.steps = {}
		tip(p)
		R.runSteps()
		T.eq(#R.joins, 1, "queued again once the last one ran")
		w.clock = w.clock + 0.01
		R.runJoins()
		T.eq(tool._st.arm, nil)
		reads = 0
		R.steps = {}
		T.eq(B.tree(tip(p)).children[1].text, "Attract Farm near e50")
		R.runSteps()
		T.eq(reads, 0); T.eq(#R.joins, 0, "nothing armed: no join")
		-- a clock gone back (a load) forgets it too
		tool._onSelect(params, 50)
		tip(p); R.runSteps()
		w.clock = w.clock - 1
		R.runJoins()
		T.eq(tool._st.arm, nil)
		-- a join dropped before it ran (base runs them without pcall): the
		-- next first click queues one again
		R.steps = {}
		tool._onSelect(params, 50)
		tip(p); R.runSteps()
		T.eq(#R.joins, 1)
		R.joins = {}
		-- the time ran out unseen; a click arms afresh (nothing sent)
		w.clock = w.clock + 6
		tool._onSelect(params, 50)
		T.eq(tool._st.arm.at, w.clock)
		T.eq(#R.joins, 0, "nothing sent")
		R.steps = {}
		tip(p); R.runSteps()
		T.eq(#R.joins, 1, "queued again after a lost join")
		w.clock = w.clock + 5.01
		R.runJoins()
		T.eq(tool._st.arm, nil)
		T.eq(#w.kinds("event"), 0)
	end)

	T.test("tool: armedFor and expire, pure", function()
		T.eq(A.armedFor(nil, 50, "farm"), false)
		T.eq(A.armedFor({ town = 50, tag = "farm", at = 1 }, nil, "farm"), false)
		T.eq(A.armedFor({ town = 50, tag = "farm", at = 1 }, 50, "coal_mine"), false)
		T.eq(A.armedFor({ town = 50, tag = "farm", at = 1 }, 50, "farm"), true)
		local st = { arm = { town = 50, tag = "farm", at = 1 } }
		A.expire(st, nil); T.truthy(st.arm ~= nil, "no time: kept")
		A.expire(st, 6); T.truthy(st.arm ~= nil, "5 s: kept")
		A.expire(st, 6.001); T.eq(st.arm, nil)
		st.arm = { town = 50, tag = "farm", at = 1 }
		A.expire(st, 0.5); T.eq(st.arm, nil, "a clock gone back")
		A.expire(nil, 1); A.expire({}, 1); A.expire({ arm = "x" }, 1)
	end)

	T.test("tool: odd params and a failing tooltip leave nothing behind (guarded, no node outside the tree)", function()
		local w = game()
		local tool, R, B = gui(w)
		T.eq(tool._onHover(nil, 50) ~= nil, true, "no params: the town without a type, no error")
		tool._onSelect(nil, 50)
		tool._onSelect({ customParam = {} }, 50)
		R.runJoins()
		T.eq(#w.kinds("event"), 0)
		local tip = R.recipes[tool._Tooltip]
		-- no params: an empty layout
		local node = tip(nil)
		T.eq(B.tree(node).w, "BoxLayout")
		T.eq(#B.outside(node), 0)
		-- odd lines: an unknown kind falls back, no error
		node = tip({ hover = { { text = "x", kind = "odd" } } })
		T.eq(B.tree(node).children[1].meta.class, A.CLASSES.info)
		-- a builtin that raises: the empty fallback fails too, nil and logged
		B.broken = true
		local before = B.made
		T.eq(tip({ hover = { { text = "x", kind = "good" } } }), nil)
		T.eq(B.made, before, "no node made")
		B.broken = false
		T.truthy(guard.count("AoM_AttractToolTooltip", "render") >= 1)
	end)

	T.test("tool: without base's helper the items are not made (no tool without its map action)", function()
		local w = game()
		local _, _, _, helper = gui(w)
		T.truthy(helper.outer ~= nil)
		w.modules["/gui/construction/construction_react_util.tl"] = {}
		local tool = T.mock.useFn(TOOL .. "@_self")
		tool._reset()
		T.eq(tool.getDefinition("r1", {}, { slot = 1 }), nil)
	end)

	T.test("click logic: pure steps, odd input", function()
		local st = {}
		T.eq(A.click(st, nil, "farm", 1, { ok = true }), "none")
		T.eq(A.click(st, 50, "farm", 1, nil), "refused")
		T.eq(A.click(st, 50, "farm", 1, { ok = false }), "refused")
		T.eq(A.click(st, 50, "farm", 1, { ok = true }), "armed")
		T.eq(A.isArmed(st.arm, 50, "farm", 6), true, "5 s: still")
		T.eq(A.isArmed(st.arm, 50, "farm", 6.001), false)
		T.eq(A.isArmed(st.arm, 50, "farm", 0.5), false, "a clock gone back")
		T.eq(A.isArmed(st.arm, 50, "farm", nil), false)
		T.eq(A.isArmed(st.arm, 51, "farm", 2), false)
		T.eq(A.isArmed(nil, 50, "farm", 2), false)
		T.eq(A.click(st, 50, "farm", 1.2, { ok = true }), "armed", "under 0.3 s: the same press")
		T.eq(A.click(st, 50, "farm", 6, { ok = true }), "send")
		T.eq(A.sentOpen({ at = 10 }, 50), true); T.eq(A.sentOpen({ at = 10 }, 50.1), false)
		T.eq(A.sentOpen({ at = 10 }, 9), false); T.eq(A.sentOpen(nil, 1), false); T.eq(A.sentOpen({}, 1), false)
		T.eq(A.withPending(nil), nil)
		local pq = A.withPending({ ok = true, reasons = { "a" }, t = { tip_pending = "p" } })
		T.eq(pq.ok, false); T.eq(pq.reasons[2], "p")
		T.eq(st.arm, nil)
		A.hover({}, 50, "farm", 1)
		T.eq(A.outcome(nil, {}), nil)
		T.eq(A.outcome({ town = 50, seq = 2 }, { last = { k = "attract", e = 50, r = "attracted", n = 2 } }), nil, "not newer")
		T.eq(A.outcome({ town = 50, seq = 2 }, { last = { k = "attract", e = 51, r = "attracted", n = 3 } }), nil, "another town")
		T.eq(A.outcome({ town = 50, seq = 2 }, { last = { k = "attract", e = 50, r = "attracted", n = 3 } }), "close")
		T.eq(A.outcome({ town = 50 }, { last = { k = "attract", e = 50, r = "noplace", n = 1 } }), "done")
		T.eq(#A.lines(nil, "hover"), 0); T.eq(#A.lines({}, "hover"), 0)
		T.eq(#A.lines({ t = {}, ok = false, town = "x" }, "hover"), 1, "no reasons: one generic line")
		-- a cycle in the cargo does no harm
		local c = { name = "Coal" }
		c.self = c
		T.eq(A.description({ name = "X", ins = { c }, outs = { c } }, { item_desc = "{1}" }), "X\nCoal → Coal", "no labels: the lines it has")
		T.eq(A.fill("{1}-{2}-{3}", "a", nil, 3), "a--3")
	end)

	T.test("notice: built - the town, the type, the cost and the wait; the camera to the new industry; the prospection sound", function()
		local w = game()
		w.gameTime = 1000
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick(); w.tick()
		local ev = {}
		for _, c in ipairs(w.kinds("event")) do if c.id == "Notifications" then ev[#ev + 1] = c end end
		T.eq(#ev, 1)
		T.eq(ev[1].name, "add"); T.eq(ev[1].p.type, NOTICE); T.eq(ev[1].p.autoDismissDuration, 60000)
		local p = ev[1].p.params
		T.eq(p.kind, "attracted"); T.eq(p.param, "attracted"); T.eq(p.town, "e50"); T.eq(p.tag, "farm")
		T.eq(p.cost, 500000); T.eq(p.industry, 1000); T.eq(p.wait, LEN)
		local build = T.mock.useFn(NOTICE .. "@build")
		local focused, selected = nil, nil
		api.gui = {
			camera = { focusEntity = function(e) focused = e end },
			fireReactEvent = function(name, x) selected = { name, x.entity } end,
			genericRep = { find = function() return 1 end, get = function() return { data = { Prospection = { "p.wav" } } } end },
		}
		local d = build(p, "en")
		local first, second = d.description:match("^(.-)\n(.*)$")
		T.eq(first, "Farm attracted near e50 (500,000)")
		T.truthy(second:find("^Until the next attraction: Cooldown: %d+ Years"), second)
		T.eq(d.title, "Industry attraction")
		T.eq(d.icon, "::/game_mechanics/notifications/gui/icons/building_industry_checkmark.tga")
		T.eq(d.previewImage, "ui/construction/industry/farm@2x.tga")
		T.eq(d.soundOnMount[1], "p.wav")
		T.eq(d.wouldClick(), true); T.eq(focused, nil, "would: no move")
		T.eq(d.onClick(false), true); T.eq(focused, 1000); T.eq(selected[1], "selectEntity"); T.eq(selected[2], 1000)
		-- the industry gone: no click
		w.entities[1000] = nil
		T.eq(d.wouldClick(), false)
		-- ja
		T.truthy(build(p, "ja").description:find("e50 の近くに", 1, true))
		-- the setting none: no wait line
		p.wait = 0
		T.eq(build(p, "en").description, "Farm attracted near e50 (500,000)")
		-- no sounds readable: none, no error
		api.gui = nil
		T.eq(build(p, "en").soundOnMount, nil)
	end)

	T.test("notice: no place, not enough money, the wait, not built - each says it and that nothing is billed", function()
		local build = T.mock.useFn(NOTICE .. "@build")
		local function kinds(w)
			local out = {}
			for _, c in ipairs(w.kinds("event")) do if c.id == "Notifications" then out[#out + 1] = c.p.params.kind end end
			return table.concat(out, ",")
		end
		local w = game({ spawnFails = true })
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		T.eq(kinds(w), "noplace")
		local p = w.kinds("event")[1].p.params
		local d = build(p, "en")
		T.eq(d.description, "No place was found, so nothing was attracted. Nothing is billed.")
		T.eq(d.icon, "::/game_mechanics/notifications/gui/icons/building_industry_x.tga")
		T.eq(d.onClick, nil)
		w = game({ balance = 10 })
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		T.eq(kinds(w), "poor")
		T.eq(build(w.kinds("event")[1].p.params, "en").description, "Not enough money, so Farm was not attracted near e50. Nothing is billed.")
		w = game({ buildWorks = false })
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		now = now + 31
		w.tick()
		T.eq(kinds(w), "failed")
		T.eq(build(w.kinds("event")[1].p.params, "en").description, "Farm was not built near e50. Nothing is billed.")
		w = attracted(nil, 1000)
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		T.eq(kinds(w), "attracted,cooldown")
		T.truthy(build(w.kinds("event")[2].p.params, "en").description:find("cooldown", 1, true))
		-- not a town: failed, named "?"
		w = game()
		w.event(EV_ATTRACT, { town = 100, type = "farm" })
		w.tick()
		T.eq(kinds(w), "failed")
		T.truthy(build(w.kinds("event")[1].p.params, "en").description:find("near ?", 1, true))
		-- odd params: nothing, no error
		T.eq(build(nil, "en"), nil); T.eq(build({ kind = "odd" }, "en"), nil)
		T.eq(T.mock.useFn(NOTICE .. "@useDataState")({ kind = "noplace" }) ~= nil, true)
		-- closures send no notice
		w = game()
		w.event(EV_CLOSE, { industry = 100 })
		w.tick(); w.tick()
		T.eq(kinds(w), "")
	end)

	T.test("notice: a failed send is logged and the result kept, the bill not doubled", function()
		local w = game()
		local real = api.cmd.makeScriptingSendEventCmd
		api.cmd.makeScriptingSendEventCmd = function(src, id, name, p)
			if id == "Notifications" then error("no notifications") end
			return real(src, id, name, p)
		end
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick(); w.tick(); w.tick()
		api.cmd.makeScriptingSendEventCmd = real
		T.eq(slice(w).last.r, "attracted")
		T.eq(#w.kinds("journal"), 1)
		T.eq(w.logsWith("attract notice attracted near e50 not sent"), 1)
	end)

	T.test("save: a request the town card queued in an older save still runs, the state's form unchanged", function()
		T.eq(f.gameScript.stateVersion, 1)
		local w = game()
		w.gameTime = 1000
		w.state.data = w.state.data or { core = {}, f = {}, v = {} }
		-- as the card left it: one attraction waiting, the wait of an older one over
		w.state.data.f.industry_closure = { seq = 5, queue = { { k = "attract", e = 50, tag = "farm" } }, attracted_at = 1000 - LEN - 1,
			recent = { { k = "attract", e = 50, r = "noplace", n = 5 } }, last = { k = "attract", e = 50, r = "noplace", n = 5 } }
		w.state.data.v.industry_closure = 1
		w.tick(); w.tick()
		T.eq(slice(w).last.r, "attracted"); T.eq(slice(w).last.n, 6)
		T.eq(slice(w).attracted_at, 1000)
		T.eq(#slice(w).recent, 2)
		T.eq(#w.kinds("journal"), 1)
		-- the keys the state holds are those it held before
		local known = { seq = true, queue = true, attracted_at = true, recent = true, last = true, busy = true, month_summary = true, month_summary_prev = true, inBuild = true }
		for k in pairs(slice(w)) do T.truthy(known[k], "state key " .. k) end
	end)

	------------------------------------------------------------------------
	-- only the types the map has a demand or a use for (D-20261119-10)
	------------------------------------------------------------------------

	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local CHEM = "industry/chemical_plant.con"

	-- a town's cargoNeeds as the engine gives them: { cargo type, factor }
	-- pairs per district (residential, commercial, industrial), userdata
	local function needs(w, town, ids)
		local list = {}
		for _, id in ipairs(ids) do list[#list + 1] = T.mock.userdata({ id, 1 }) end
		w.components[town].TOWN.cargoNeeds = T.mock.userdata({ T.mock.userdata({}), T.mock.userdata(list), T.mock.userdata({}) })
	end

	-- one more industry on the map of a construction file
	local function industry(w, id, fileName)
		w.add(id, "INDUSTRY", { construction = id + 1, level = 1 })
		w.add(id + 1, "CONSTRUCTION", { fileName = fileName, industries = T.mock.userdata({ id }),
			depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
	end

	-- a chemical plant making fertilizer (what the farm takes in), for the
	-- "used as an input" case; fn runs with it in the repository and the
	-- climate, and the month under the tests' control
	local function withChem(fn)
		RES[CHEM] = { id = 4, placementTag = "chemical_plant", isIndustry = true, availability = {},
			description = { name = "Chemical plant" },
			updateScript = { params = { stockListConfig = {
				stocks = { { type = "INPUT_STOCK", cargoType = GRAIN, capacity = 50 }, { type = "OUTPUT_STOCK", cargoType = FERT, capacity = 400 } },
				rules = { { input = { { 1 } }, output = { [FERT] = 8 }, capacity = 20 } },
			} } } }
		local savedKey = perf._monthKeyFn
		local month = { "1909-11" }
		perf._monthKeyFn = function() return month[1] end
		local ok, err = pcall(fn, month)
		perf._monthKeyFn = savedKey
		RES[CHEM] = nil
		T.truthy(ok, tostring(err))
	end
	local PLACEMENT = { coal_mine = {}, farm = {}, chemical_plant = {} }

	local function slotOf(tag)
		for i, e in ipairs(A.slots(world.types(), world.typeInfos())) do
			if e.tag == tag then return i end
		end
	end

	T.test("demand: the reason - a town's demand, an industry's input or one on the map opens it; none greys it", function()
		local t = { tip_demand = "No town or industry wants {1} yet", tip_demand_none = "Nothing on the map wants its cargo yet", list_sep = ", " }
		local farm = { tag = "farm", outs = { { name = "Grain", id = 14 } } }
		local snap = { demanded = {}, used = {}, present = {} }
		T.eq(A.demandReason(farm, snap, t), "No town or industry wants Grain yet")
		T.eq(A.demandReason(farm, { demanded = { [14] = true }, used = {}, present = {} }, t), nil, "a town demands it")
		T.eq(A.demandReason(farm, { demanded = {}, used = { [14] = true }, present = {} }, t), nil, "an industry takes it in")
		T.eq(A.demandReason(farm, { demanded = {}, used = {}, present = { farm = true } }, t), nil, "one on the map")
		-- another type's presence does not open it
		T.eq(A.demandReason(farm, { demanded = { [13] = true }, used = { [12] = true }, present = { coal_mine = true } }, t), "No town or industry wants Grain yet")
		-- two outputs: one wanted is enough; the names of both when none is
		local two = { tag = "mill", outs = { { name = "Planks", id = 21 }, { name = "Sawdust", id = 22 } } }
		T.eq(A.demandReason(two, { demanded = { [22] = true } }, t), nil)
		T.eq(A.demandReason(two, {}, t), "No town or industry wants Planks, Sawdust yet", "empty snapshot fields: no demand")
		-- unknown: nothing greyed (no snapshot, no output, an output without an id)
		T.eq(A.demandReason(farm, nil, t), nil)
		T.eq(A.demandReason({ tag = "x", outs = {} }, snap, t), nil)
		T.eq(A.demandReason({ tag = "x" }, snap, t), nil)
		T.eq(A.demandReason({ tag = "x", outs = { { name = "Odd" } } }, snap, t), nil)
		T.eq(A.demandReason({ tag = "x", outs = { { name = "Grain", id = 14 }, { name = "Odd" } } }, snap, t), nil)
		T.eq(A.demandReason(nil, snap, t), nil); T.eq(A.demandReason("x", snap, t), nil)
		-- a cargo without a name: the general words; no labels: no error
		T.eq(A.demandReason({ tag = "x", outs = { { id = 9 } } }, snap, t), "Nothing on the map wants its cargo yet")
		T.eq(A.demandReason(farm, snap, nil), "")
		-- a type with constructions of other outputs: any of them wanted opens it
		local made = A.outsOf({ { outs = { { name = "Grain", id = 14 } } }, { outs = { { name = "Grain", id = 14 }, { name = "Hay", id = 15 } } }, {}, "x" })
		T.eq(#made, 2); T.eq(made[2].name, "Hay")
		T.eq(A.demandReason({ tag = "farm", outs = farm.outs, made = made }, { demanded = { [15] = true } }, t), nil)
		T.eq(A.demandReason({ tag = "farm", outs = farm.outs, made = made }, snap, t), "No town or industry wants Grain, Hay yet")
		T.eq(#A.outsOf(nil), 0)
		-- the words (provisional, D-20261117-45's red reasons)
		T.eq(f.strings.tip_demand.ja, "まだ{1}を求める町や、原料に使う産業がありません")
		T.eq(f.strings.tip_demand_none.ja, "まだ、この産物を求める町や、原料に使う産業がありません")
		T.truthy(f.strings.tip_demand.en ~= nil and f.strings.tip_demand_none.en ~= nil)
	end)

	T.test("demand: the map read - towns' needs, the inputs of the industries there, the types there; unreadable parts", function()
		withChem(function()
			local w = game({ placement = PLACEMENT })
			-- no town with readable needs: nothing to go by
			T.eq(world.readDemand(), nil)
			needs(w, 50, { 14 })
			industry(w, 110, FARM)
			local s = world.readDemand()
			T.truthy(s.demanded[14], "the town demands grain")
			T.truthy(s.used[13], "the farm takes fertilizer in")
			T.eq(s.used[11], nil, "the coal mine's tools only boost it: no input")
			T.truthy(s.present.coal_mine); T.truthy(s.present.farm); T.eq(s.present.chemical_plant, nil)
			-- the cargo ids of a type's cargo (as the towns name them)
			T.eq(world.typeInfos().farm[1].outs[1].id, 14); T.eq(world.typeInfos().farm[1].ins[1].id, 13)
			-- an industry whose construction is gone or unknown, and one more town
			-- with needs unreadable: left out, no error
			w.add(120, "INDUSTRY", { construction = 999 })
			industry(w, 130, "industry/unknown.con")
			w.add(60, "TOWN", setmetatable({}, { __index = function() error("unreadable") end }))
			s = world.readDemand()
			T.truthy(s.demanded[14]); T.truthy(s.present.farm)
			-- a construction of the type not among its known ones (not found by
			-- id): the inputs of all the type's constructions
			local savedFind = api.res.constructionRep.find
			api.res.constructionRep.find = function(name)
				if name == "industry/farm_v2.con" then return 77 end
				return savedFind(name)
			end
			local savedGet = api.res.constructionRep.get
			api.res.constructionRep.get = function(id)
				if id == 77 then return { placementTag = "farm", isIndustry = true } end
				return savedGet(id)
			end
			w.entities[110], w.byType.INDUSTRY[110] = nil, nil
			industry(w, 140, "industry/farm_v2.con")
			s = world.readDemand()
			api.res.constructionRep.find, api.res.constructionRep.get = savedFind, savedGet
			T.truthy(s.present.farm); T.truthy(s.used[13], "the farm's inputs from its known constructions")
			-- the industry walk failing: nothing to go by (the types on the map
			-- would be greyed otherwise)
			local real = api.engine.forEachEntityWithComponent
			api.engine.forEachEntityWithComponent = function(fn, t)
				if t == "INDUSTRY" then error("walk failed") end
				return real(fn, t)
			end
			s = world.readDemand()
			api.engine.forEachEntityWithComponent = real
			T.eq(s, nil)
		end)
	end)

	T.test("demand: read once a calendar month, the month looked at once a real second; unreadable is asked again", function()
		withChem(function(month)
			local w = game({ placement = PLACEMENT })
			needs(w, 50, { 14 })
			world._resetDemand()
			local s = world.demand()
			T.truthy(s.demanded[14]); T.eq(world._demandReads, 1)
			-- many asks in the same second and across seconds of the month: one read
			for _ = 1, 50 do world.demand() end
			now = now + 1; world.demand(); now = now + 30; world.demand()
			T.eq(world._demandReads, 1)
			-- a town's new demand counts from the next month on
			needs(w, 50, { 14, 13 })
			now = now + 1
			T.eq(world.demand().demanded[13], nil, "same month: as read")
			month[1] = "1909-12"
			T.eq(world.demand().demanded[13], nil, "same second: the month not looked at")
			now = now + 1
			T.truthy(world.demand().demanded[13], "next month: read again")
			T.eq(world._demandReads, 2)
			-- no readable date: every DEMAND_FALLBACK_SECONDS real seconds
			month[1] = nil
			world._resetDemand()
			now = 60 * 100000
			world.demand(); now = now + 59; world.demand()
			T.eq(world._demandReads, 1)
			now = now + 1; world.demand()
			T.eq(world._demandReads, 2)
			-- unreadable: not kept, asked again the next second (not every call)
			month[1] = "1910-01"
			world._resetDemand()
			w.components[50].TOWN.cargoNeeds = nil
			T.eq(world.demand(), nil); T.eq(world.demand(), nil)
			T.eq(world._demandReads, 1)
			needs(w, 50, { 14 })
			now = now + 1
			T.truthy(world.demand() ~= nil); T.eq(world._demandReads, 2)
			now = now + 1; world.demand()
			T.eq(world._demandReads, 2, "then kept for the month")
			-- a read that raises: nil, no error
			world._resetDemand()
			local real = world.readDemand
			world.readDemand = function() error("boom") end
			T.eq(world.demand(), nil)
			world.readDemand = real
		end)
	end)

	T.test("demand: the build menu's items in both tabs stay listed, greyed with the reason while nothing wants them", function()
		withChem(function(month)
			local w = game({ placement = PLACEMENT })
			needs(w, 50, {})
			local tool = gui(w)
			local iChem, iFarm, iCoal = slotOf("chemical_plant"), slotOf("farm"), slotOf("coal_mine")
			T.truthy(iChem and iFarm and iCoal)
			for _, i in ipairs({ iChem, iFarm, iCoal }) do T.eq(tool.isDisabled("r", {}, { slot = i }), false, "listed: slot " .. i) end
			local chem = tool.getDefinition("r", {}, { slot = iChem })
			local farm = tool.getDefinition("r", {}, { slot = iFarm })
			local coal = tool.getDefinition("r", {}, { slot = iCoal })
			-- processing works, nothing wants grain... fertilizer: greyed with vanilla's field
			T.eq(chem.menuCategory.categories[1].category, "hummer_aom_attraction")
			T.eq(chem.disabled.message, "No town or industry wants Fertilizer yet")
			T.eq(farm.disabled.message, "No town or industry wants Grain yet")
			-- read many times a frame: the reason made once per snapshot
			local before = tool._reasonsMade()
			for _ = 1, 100 do local _ = farm.disabled and farm.disabled.message end
			T.eq(tool._reasonsMade() - before, 0, "farm's reason kept")
			-- the raw tab (Prospecting): the coal mine is on the map
			T.eq(coal.menuCategory.categories[1].category, "prospections")
			T.eq(coal.disabled, nil, "one on the map: open")
			-- the rest of the definition as before; the field is not a stored key
			T.eq(farm.name, "Attract Industry: Farm"); T.eq(farm.customAction.customParam.tag, "farm")
			local keys = {}
			for k in pairs(farm) do keys[k] = true end
			T.eq(keys.disabled, nil)
			-- a farm on the map takes fertilizer in: the chemical plant opens the
			-- next month (the menu keeps the definition: the same table answers)
			industry(w, 110, FARM)
			now = now + 1
			T.eq(chem.disabled.message, "No town or industry wants Fertilizer yet", "same month")
			month[1] = "1909-12"; now = now + 1
			T.eq(chem.disabled, nil, "used as an input")
			T.eq(farm.disabled, nil, "on the map now")
			-- a coal mine without one on the map and without a demand: greyed in
			-- the Prospecting tab too
			w.entities[100], w.byType.INDUSTRY[100] = nil, nil
			month[1] = "1910-01"; now = now + 1
			T.eq(coal.disabled.message, "No town or industry wants Coal yet")
			needs(w, 50, { 12 })
			month[1] = "1910-02"; now = now + 1
			T.eq(coal.disabled, nil, "a town demands coal")
			-- the map unreadable: nothing greyed
			w.components[50].TOWN.cargoNeeds = nil
			month[1] = "1910-03"; now = now + 1
			T.eq(coal.disabled, nil); T.eq(farm.disabled, nil)
			-- a reason function that raises: open, no error
			local d = A.definition("r", 1, { tag = "x", outs = {} }, {}, {}, "TOWN", nil, function() error("boom") end)
			T.eq(d.disabled, nil)
			T.eq(A.definition("r", 1, { tag = "x" }, {}, {}, "TOWN").disabled, nil, "no function: never greyed")
		end)
	end)

	T.test("demand: the map's tooltip says the same and refuses the click; with other reasons, all of them", function()
		withChem(function()
			local w = game({ placement = PLACEMENT })
			needs(w, 50, { 12 })
			local tool, R = gui(w)
			local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
			T.eq(q.ok, false); T.eq(q.noDemand, true)
			T.eq(q.reasons[1], "No town or industry wants Grain yet")
			local got = texts(A.lines(q, "hover"))
			T.eq(got[1], "bad:No town or industry wants Grain yet"); T.eq(got[2], "bad:Cost: 500,000")
			-- a click arms nothing and sends nothing
			local params = { customParam = { tag = "farm", slot = slotOf("farm") }, abort = function() end }
			tool._onSelect(params, 50); w.clock = w.clock + 1; tool._onSelect(params, 50)
			R.runJoins()
			T.eq(tool._st.arm, nil); T.eq(#w.kinds("event"), 0, "nothing sent")
			-- the coal mine (on the map) and a demanded type stay open
			q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" })
			T.eq(q.ok, true); T.eq(q.noDemand, nil)
			-- every reason at once: the year, no demand and no money
			w.balance = 10
			RES[CHEM].availability = { yearFrom = 1950, yearTo = 0 }
			world._resetNames()
			q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "chemical_plant" })
			RES[CHEM].availability = {}
			world._resetNames()
			T.eq(#q.reasons, 3); T.eq(q.reasons[1], "Chemical plant cannot be built this year")
			T.eq(q.reasons[2], "No town or industry wants Fertilizer yet"); T.eq(q.reasons[3], "499,990 short of money")
			-- the game script does not check it (as the year): a request queued in
			-- an older save, or sent before the month turned, still runs
			w.balance = 10000000
			w.event(EV_ATTRACT, { town = 50, type = "farm" })
			w.tick(); w.tick()
			T.eq(slice(w).last.r, "attracted")
		end)
	end)

	T.test("strings: the tool's words are the spec's (tab, item, tooltip, notices)", function()
		local s = f.strings
		T.eq(s.attract_title.ja, "産業の誘致"); T.eq(s.attract_title.en, "Industry attraction")
		T.eq(s.item_name.ja, "産業を誘致： {1}")
		T.eq(s.tip_choose.ja, "産業を誘致する町を選択")
		T.eq(s.tip_here.ja, "{1} の近くに {2} を誘致")
		T.eq(s.tip_here_note.ja, "クリックで選び、もう一度クリックで誘致")
		T.eq(s.tip_armed.ja, "もう一度クリックすると、{1} の近くに {2} を誘致します")
		T.eq(s.tip_poor.ja, "所持金が {1} 足りません")
		T.eq(s.notice_attracted.ja, "{1} の近くに {2} を誘致しました（{3}）")
		T.eq(s.notice_noplace.ja, "置き場所が見つからなかったので、誘致しませんでした。請求はありません。")
		-- the card's words are gone
		for _, k in ipairs({ "attract_lead", "attract_choose", "attract_pick", "attract_button", "attract_sent", "attract_none" }) do T.eq(s[k], nil, k) end
	end)
end

T.test("proposalPos: a Proposal's toAdd (as the engine gives it), then the older shapes", function()
	local function t(x, y) return { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, 0, 1 } end
	local x, y = world.proposalPos({ toAdd = T.mock.userdata({ { transf = t(10, 20) } }) })
	T.eq(x, 10); T.eq(y, 20)
	x, y = world.proposalPos({ toAdd_native = T.mock.userdata({ { transf = t(3, 4) } }) })
	T.eq(x, 3); T.eq(y, 4)
	x = world.proposalPos({ constructionsToAdd = { { transf = t(5, 6) } } })
	T.eq(x, 5)
	T.eq(world.proposalPos({}), nil)
end)

T.test("teardown: os.time back", function()
	os.time = realTime
	T.truthy(os.time() ~= nil)
end)
