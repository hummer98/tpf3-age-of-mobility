-- industry_closure: closing an industry (at once, billed once it is seen
-- gone) and attracting one for money (paid when applied for, built 30-45
-- days later in the band or refunded; the next attraction's condition).
-- The costs (index-linked, a closure above an attraction), the money
-- check, the game script's queue, the GUI quotes, the dialog, the town
-- window's line, the cards, and nothing while off.
local T = ...

local f = T.feature("industry_closure")
local cost = require "hummer_age_of_mobility::/features/industry_closure/cost.lua"
local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
local panel = require "hummer_age_of_mobility::/features/industry_closure/panel.lua"
local P = require "hummer_age_of_mobility::/core/price_index.lua"
local job = require "hummer_age_of_mobility::/features/industry_closure/job.lua"
local band = require "hummer_age_of_mobility::/features/industry_closure/band.lua"
local forbid = require "hummer_age_of_mobility::/features/industry_closure/forbid.lua"
-- the timeout the tests draw: the shortest unless a test says otherwise
forbid.random = function() return 0 end
-- the mock's default year is 1200 ms: a game day
local DAY = 1200 / 365.25
-- the wait the tests draw: the shortest unless a test says otherwise
job.random = function(a) return a end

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
	[TOOLS] = { id = 11, name = "Tools", icon = "cargos/tools@2x.tga", category = "tools" },
	[COALC] = { id = 12, name = "Coal", icon = "cargos/coal@2x.tga", category = "coal" },
	[FERT] = { id = 13, name = "Fertilizer", icon = "cargos/fertilizer@2x.tga", category = "fertilizer" },
	[GRAIN] = { id = 14, name = "Grain", icon = "cargos/grain@2x.tga", category = "grain" },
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
	-- vanilla's industries game script (entity 900): its state as the
	-- GAME_SCRIPT component reads it, and state_native's insert writing
	-- the real one (w.inserts: what was written; w.insertLost: the write
	-- is lost, as one overwritten by vanilla's own set in the same tick)
	w.inserts = {}
	w.vanilla = { state = opts.vanillaState or { forbiddenTags = {} } }
	w.vanilla.state_native = { insert = function(_self, k, v)
		w.inserts[#w.inserts + 1] = { k = k, v = v }
		if w.insertLost then return end
		w.vanilla.state[k] = v
	end }
	if not opts.noVanillaScript then w.add(900, "GAME_SCRIPT", w.vanilla) end
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function(name)
		if name == "::/game_mechanics/industries/industries.gs" and not opts.noVanillaScript then return 900 end
		return -1
	end }
	-- the game's tick (updateCount) and gameTime apart; dt of an update
	w.updateCount = 5000
	w.components[0].GAME_TIME = setmetatable({}, { __index = function(_, k)
		if k == "updateCount" then return w.updateCount end
		return w.gameTime
	end })
	w.dt = opts.dt or 0.2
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
		getAll = function()
			local out = {}
			for name, c in pairs(CARGO) do out[c.id] = name end
			return out
		end,
	}
	api.res.economyRep = {
		find = function() return 7 end,
		-- chains: the climate's cargoRequiredIndustries (none: unread)
		get = function() return { placementParams = opts.placement or { coal_mine = {}, farm = {} }, cargoRequiredIndustries = opts.chains,
			cargoCategories = opts.categories } end,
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
				transf = p.constructionsToAdd[1].transf, params = { seed = ind * 10 },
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
		T.worker(w.names, w).update(nil, w.state, w.dt)
	end
	w.event = function(name, p)
		return T.worker(w.names, w).handleEvent(nil, w.state, "", ID, name, p)
	end
	-- a GUI event as the game delivers it: only a name some game script
	-- subscribes (gameScript.events, dispatch's subscribeToEvent) reaches
	-- guiHandleEvent; the rest come back with no answer (the town banner
	-- asked an unsubscribed name and never got one, E-20261128-10)
	w.subscribed = function(name)
		for _, n in ipairs(w.names) do
			for _, e in ipairs(T.feature(n).gameScript and T.feature(n).gameScript.events or {}) do
				if e == name then return true end
			end
		end
		return false
	end
	w.gui = function(name, p)
		if not w.subscribed(name) then return nil end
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
	-- the mock's year is 1200 ms: a month is 100; the attraction applied
	-- for in month 2 is built in it (30 days: under 99 ms)
	w.gameTime = 200
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = 250
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	local last = slice(w).last
	T.eq(last.r, "closed"); T.eq(last.t, 250); T.eq(last.month, 2); T.eq(last.name, "e100"); T.eq(last.town, nil)
	w.gameTime = slice(w).job.due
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
	-- then the attraction: applied for (paid), nothing built yet
	w.tick()
	T.eq(#w.kinds("journal"), 2)
	T.eq(slice(w).job.tag, "farm")
	-- the same town and type twice in the queue is one request; another
	-- type is not
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	T.eq(#slice(w).queue, 1)
	w.event(EV_ATTRACT, { town = 50, type = "coal_mine" })
	T.eq(#slice(w).queue, 2)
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

------------------------------------------------------------------------
-- the closed type kept from spawning (forbid.lua, D-20261211-02 (2))
------------------------------------------------------------------------

-- closes the coal mine: the request, then the removal seen
local function closeMine(w)
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
end

T.test("forbid: the timeout is vanilla's, 0.5 to 1 year in ticks of the update's dt", function()
	T.eq(forbid.GS, "::/game_mechanics/industries/industries.gs")
	T.eq(forbid.years(0), 0.5); T.eq(forbid.years(1), 1.0); T.eq(forbid.years(0.5), 0.75)
	-- ceil(years x a default year in ms / (1000 x dt))
	T.eq(forbid.ticks(0.5, 1200, 0.2), 3)
	T.eq(forbid.ticks(1.0, 730500, 0.2), 3653)
	T.eq(forbid.ticks(0.75, 1200, 0.25), math.ceil(0.75 * 1200 / 250))
	-- a paused game (dt 0) or nothing readable: no count
	T.eq(forbid.ticks(0.5, 1200, 0), nil); T.eq(forbid.ticks(0.5, nil, 0.2), nil); T.eq(forbid.ticks(nil, 1200, 0.2), nil)
end)

T.test("forbid: placed as vanilla places it, sorted by untilTick, one entry per tag", function()
	local list = { { tag = "farm", untilTick = 10 }, { tag = "coal_mine", untilTick = 20 }, { tag = "iron_ore_mine", untilTick = 30 } }
	local out = forbid.place(list, "coal_mine", 25)
	T.eq(#out, 3)
	T.eq(out[1].tag, "farm"); T.eq(out[2].tag, "coal_mine"); T.eq(out[2].untilTick, 25); T.eq(out[3].tag, "iron_ore_mine")
	-- the list given is not changed (a new one is written whole)
	T.eq(list[2].untilTick, 20)
	-- earliest and latest
	T.eq(forbid.place(list, "oil_well", 5)[1].tag, "oil_well")
	T.eq(forbid.place(list, "oil_well", 99)[4].tag, "oil_well")
	-- empty, nil, and entries of another shape are left out
	T.eq(#forbid.place({}, "farm", 1), 1)
	T.eq(#forbid.place(nil, "farm", 1), 1)
	T.eq(#forbid.place({ "x", { tag = 3, untilTick = 1 }, { tag = "a" } }, "farm", 1), 1)
	T.eq(forbid.holds(out, "coal_mine", 25), true); T.eq(forbid.holds(out, "coal_mine", 26), false); T.eq(forbid.holds(nil, "farm", 1), false)
end)

T.test("forbid: a closure writes its type into vanilla's forbiddenTags, the shape and length vanilla uses", function()
	local w = game({ vanillaState = { forbiddenTags = { { tag = "farm", untilTick = 4000 }, { tag = "farm2", untilTick = 999999 } }, version = 1 } })
	closeMine(w)
	T.eq(slice(w).last.r, "closed")
	T.eq(#w.inserts, 1)
	T.eq(w.inserts[1].k, "forbiddenTags")
	-- 0.5 years (the draw 0) of 1200 ms at dt 0.2: 3 ticks after the tick now
	local list = w.vanilla.state.forbiddenTags
	T.eq(#list, 3)
	T.eq(list[1].tag, "farm"); T.eq(list[2].tag, "coal_mine"); T.eq(list[2].untilTick, 5003); T.eq(list[3].tag, "farm2")
	-- nothing else of vanilla's state is touched
	T.eq(w.vanilla.state.version, 1)
	local r = slice(w).forbid[1]
	T.eq(r.tag, "coal_mine"); T.eq(r.years, 0.5); T.eq(r.tick, 5000); T.eq(r.dt, 0.2); T.eq(r.untilTick, 5003)
	T.eq(r.status, "written"); T.eq(r.tries, 1)
	-- read back on a later tick: confirmed, no second write
	w.updateCount = 5001
	w.tick()
	T.eq(slice(w).forbid[1].status, "confirmed")
	T.eq(#w.inserts, 1)
	T.eq(w.logsWith("closed coal_mine kept from spawning until tick 5003 (0.50 years)"), 1)
	-- nothing more to do: no more writes
	w.updateCount = 5002
	for _ = 1, 3 do w.tick() end
	T.eq(#w.inserts, 1)
	-- the journal's old closure log is not sent any more (40459 neither writes nor reads it)
	T.eq(#w.kinds("journallog"), 0)
end)

T.test("forbid: the longest draw is a year, as vanilla's", function()
	forbid.random = function() return 1 end
	local w = game()
	closeMine(w)
	forbid.random = function() return 0 end
	T.eq(w.vanilla.state.forbiddenTags[1].untilTick, 5000 + 6)
	T.eq(slice(w).forbid[1].years, 1.0)
end)

T.test("forbid: a write lost (overwritten in the same tick) is made again on a later tick, given up after the tries", function()
	local w = game()
	w.insertLost = true
	closeMine(w)
	T.eq(#w.inserts, 1)
	-- the same tick: not read back yet
	w.tick()
	T.eq(#w.inserts, 1)
	w.updateCount = 5001
	w.tick()
	T.eq(#w.inserts, 2); T.eq(slice(w).forbid[1].status, "written")
	-- the next write holds
	w.insertLost = false
	w.updateCount = 5002
	w.tick()
	T.eq(#w.inserts, 3)
	w.updateCount = 5003
	w.tick()
	T.eq(slice(w).forbid[1].status, "confirmed")
	-- never held: failed after forbid.TRIES writes, with one warning
	w = game()
	w.insertLost = true
	closeMine(w)
	for i = 1, forbid.TRIES + 3 do
		w.updateCount = 5000 + i
		w.tick()
	end
	T.eq(#w.inserts, forbid.TRIES)
	T.eq(slice(w).forbid[1].status, "failed")
	T.eq(w.logsWith("could not keep it from spawning"), 1)
end)

T.test("forbid: a paused game (dt 0) waits for the first step to count the ticks", function()
	local w = game({ dt = 0 })
	closeMine(w)
	T.eq(slice(w).last.r, "closed")
	T.eq(#w.inserts, 0); T.eq(slice(w).forbid[1].status, "pending")
	w.dt = 0.2
	w.updateCount = 5100
	w.tick()
	T.eq(#w.inserts, 1); T.eq(w.vanilla.state.forbiddenTags[1].untilTick, 5103)
end)

T.test("forbid: no vanilla script or no state: nothing written, no error, given up", function()
	local w = game({ noVanillaScript = true })
	closeMine(w)
	T.eq(slice(w).last.r, "closed"); T.eq(#w.kinds("journal"), 1)
	for i = 1, forbid.TRIES + 1 do
		w.updateCount = 5000 + i
		w.tick()
	end
	T.eq(#w.inserts, 0)
	T.eq(slice(w).forbid[1].status, "failed")
	T.truthy(slice(w).forbid[1].err)
	-- a state without the list yet (before vanilla's first update): written as a new one
	w = game({ vanillaState = { version = 1 } })
	closeMine(w)
	T.eq(#w.vanilla.state.forbiddenTags, 1)
end)

T.test("forbid: a failed or refused closure keeps nothing from spawning", function()
	local w = game({ balance = 10 })
	closeMine(w)
	T.eq(slice(w).last.r, "poor")
	T.eq(slice(w).forbid, nil); T.eq(#w.inserts, 0)
	w = game({ removeWorks = false })
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	now = now + 31
	w.tick()
	T.eq(slice(w).last.r, "failed")
	T.eq(slice(w).forbid, nil); T.eq(#w.inserts, 0)
end)

T.test("forbid: an empty tag is skipped, as vanilla skips it; the records kept are the last forbid.KEEP", function()
	local s = {}
	T.eq(forbid.add(s, "", 0), nil); T.eq(forbid.add(s, nil, 0), nil)
	T.eq(s.forbid, nil)
	for i = 1, forbid.KEEP + 2 do forbid.add(s, "t" .. i, i) end
	T.eq(#s.forbid, forbid.KEEP); T.eq(s.forbid[1].tag, "t3")
end)

T.test("forbid: the closed type can still be attracted while it is kept from spawning", function()
	local w = game()
	closeMine(w)
	w.updateCount = 5001
	w.tick()
	T.eq(slice(w).forbid[1].status, "confirmed")
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "coal_mine" })
	w.tick()
	local j = slice(w).job
	T.truthy(j, "the attraction is under way")
	T.eq(j.tag, "coal_mine")
	local before = #w.builds
	w.gameTime = j.due
	w.tick()
	T.eq(#w.builds, before + 1)
	T.eq(w.builds[#w.builds].p.spawn, "coal_mine")
end)

T.test("forbid: turning the feature off keeps the record", function()
	local w = game()
	closeMine(w)
	local kept = slice(w)
	local set
	T.feature("industry_closure").gameScript.onDisable({ state = { get = function() return kept end, set = function(_, v) set = v end } })
	T.eq(#set.forbid, 1); T.eq(set.forbid[1].tag, "coal_mine"); T.eq(set.queue, nil)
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
	w.tick()
	w.gameTime = slice(w).job.due
	w.tick(); w.tick()
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.truthy(w.gui(EV_RESULT, { kind = "close", entity = 100 }).text:find("Closed", 1, true))
	T.eq(#slice(w).recent, 2)
	T.eq(slice(w).recent[1].r, "attracted")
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
-- attracting (the refined attraction, D-20261128-07: paid when applied,
-- 30-45 days, then the search in the band, built or refunded)
------------------------------------------------------------------------


-- the attraction's notices sent ({ kind, params })
local function notices(w)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.kind == "event" and c.id == "Notifications" then out[#out + 1] = c.p.params end
	end
	return out
end

-- the spawn proposals the engine hands out, one per call, from a list of
-- spots ({ x, y } or false for none); the calls counted in w.draws
local function spots(w, list)
	w.draws = 0
	api.engine.util.proposal.makeIndustrySpawnProposal = function(tag, town)
		w.draws = w.draws + 1
		local s = list[w.draws]
		if s == nil then s = list[#list] end
		if not s then return nil end
		return { spawn = tag, town = town, constructionsToAdd = { { transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, s[1], s[2], 0, 1 } } } }
	end
end

-- a building of town at (x, y) (its bounding box around the point)
local function building(w, id, town, x, y)
	w.add(id, "TOWN_BUILDING", { town = town })
	w.components[id].BOUNDING_VOLUME = { bbox = { min = { x = x - 5, y = y - 5 }, max = { x = x + 5, y = y + 5 } } }
	w.townBuildings[town] = w.townBuildings[town] or {}
	table.insert(w.townBuildings[town], id)
end

-- applied for, the wait out and the search let run day by day until the
-- attraction is over (or maxDays): the game as the player leaves it going
local function settle(w, maxDays)
	w.tick()
	for _ = 1, maxDays or 60 do
		local j = slice(w).job
		if not j then return end
		if j.phase == "wait" then w.gameTime = j.due else w.gameTime = w.gameTime + DAY end
		w.tick()
	end
end

T.test("attract: paid when applied, nothing sent during the wait, then built at the spot vanilla gave", function()
	local w = game()
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local j = slice(w).job
	T.truthy(j, "the attraction is under way")
	T.eq(j.phase, "wait"); T.eq(j.days, 30); T.near(j.due, 1000 + 30 * DAY, 1e-6)
	local paid = w.kinds("journal")
	T.eq(#paid, 1); T.eq(paid[1].entry.amount, -500000)
	T.eq(w.logsWith("attract farm near e50 (town 50): paid 500,000"), 1)
	T.eq(#w.builds, 0)
	-- the wait: nothing drawn, nothing sent
	w.gameTime = j.due - 0.001
	w.tick()
	T.eq(#w.builds, 0); T.eq(slice(w).job.phase, "wait")
	-- due: one draw, in the band (no town points here), sent at once
	w.gameTime = j.due
	w.tick()
	T.eq(#w.builds, 1)
	local b = w.builds[1]
	T.eq(b.p.spawn, "farm"); T.eq(b.p.town, 50); T.eq(b.ignore, false); T.eq(b.player, false)
	T.eq(slice(w).job.phase, "build")
	-- built: the result, the notice, no second bill
	w.tick()
	T.eq(slice(w).job, nil)
	T.eq(slice(w).last.r, "attracted"); T.eq(slice(w).last.cost, 500000)
	T.eq(#w.kinds("journal"), 1)
	T.eq(w.logsWith("attracted farm (industry 1000) near e50 (town 50) at x 1500 y -2300: round 1: drawn 1"), 1)
	local n = notices(w)
	T.eq(#n, 1); T.eq(n[1].kind, "built"); T.eq(n[1].industry, 1000); T.eq(n[1].town, "e50"); T.eq(n[1].tag, "farm")
end)

T.test("attract: the wait is drawn between 30 and 45 days for each application", function()
	local function days(r)
		local j = job.new({ town = 1 }, 0, 10, r)
		return j.days, j.due
	end
	T.eq(days(function(a) return a end), 30)
	T.eq(days(function(_, b) return b end), 45)
	T.eq(select(2, days(function(_, b) return b end)), 450)
	-- out of range or failing: kept within the range
	T.eq(days(function() return 99 end), 45)
	T.eq(days(function() return 3 end), 30)
	T.eq(days(function() error("no random") end), 30)
	T.eq(days(function() return 37.9 end), 37)
	-- the random function is asked for the range itself
	local asked
	job.new({}, 0, 10, function(a, b) asked = { a, b }; return a end)
	T.eq(asked[1], 30); T.eq(asked[2], 45)
	-- no time or no day: no job (nothing could be counted)
	T.eq(job.new({}, nil, 10), nil); T.eq(job.new({}, 0, 0), nil); T.eq(job.new(nil, 0, 10), nil)
end)

T.test("attract: one under way stops every other attraction on the map, nothing paid for those", function()
	local w = game()
	w.add(60, "TOWN", {})
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.eq(#w.kinds("journal"), 1, "only the first is paid")
	T.eq(slice(w).last.r, "busy"); T.eq(slice(w).last.e, 60)
	T.eq(slice(w).job.town, 50)
	T.eq(w.logsWith("farm near e50 is under way, nothing paid"), 1)
	-- counted with the waits, apart from the failures
	T.eq(slice(w).month_summary.v.cooldown, 1); T.eq(slice(w).month_summary.v.failed, 0)
	-- the same during the search
	w.gameTime = slice(w).job.due
	w.buildWorks = false
	w.tick()
	T.eq(slice(w).job.phase, "build")
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.eq(#w.kinds("journal"), 1)
	-- the quote refuses it too
	T.eq(w.gui(EV_QUOTE_TOOL, { town = 60, type = "coal_mine" }).ok, false)
end)

T.test("attract: not enough money - nothing paid, no wait, a notice with what is short", function()
	local w = game({ balance = 499999 })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(#w.kinds("journal"), 0); T.eq(slice(w).job, nil); T.eq(slice(w).last.r, "poor")
	local n = notices(w)
	T.eq(#n, 1); T.eq(n[1].kind, "poor"); T.eq(n[1].short, 1)
	-- just enough: paid
	w.balance = 500000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(#w.kinds("journal"), 1); T.truthy(slice(w).job)
	-- infinite money (nil) and unreadable money (false) go ahead
	for _, b in ipairs({ "infinite", false }) do
		local w2 = game()
		api.engine.util.finance = { getPlayersBalance = function() if b == "infinite" then return nil end return b end }
		w2.event(EV_ATTRACT, { town = 50, type = "farm" })
		w2.tick()
		T.truthy(slice(w2).job, tostring(b))
		T.eq(slice(w2).job.paid, true)
		T.eq(w2.logsWith(b == "infinite" and "balance before infinite" or "balance before unreadable"), 1)
	end
end)

T.test("attract: the state is written only when something changed - not in the wait's quiet seconds", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local sets = w.state.sets
	for _ = 1, 10 do
		w.gameTime = w.gameTime + 1
		w.tick()
	end
	T.eq(w.state.sets, sets, "ten looks in the wait: no write")
	-- the search: a draw writes, the looks before the next day do not
	w.gameTime = slice(w).job.due
	w.tick()
	T.truthy(w.state.sets > sets, "the draw is written")
	sets = w.state.sets
	T.eq(slice(w).job.phase, "build")
	w.tick(); w.tick()
	T.eq(w.state.sets, sets, "waiting for the build: no write")
	-- 2 days on: the refusal is written
	w.gameTime = w.gameTime + 3 * DAY
	w.tick()
	T.truthy(w.state.sets > sets)
	-- built, nothing under way, the same month: no write either
	local w2 = game()
	w2.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w2, 5)
	T.eq(slice(w2).last.r, "attracted")
	sets = w2.state.sets
	w2.tick(); w2.tick()
	T.eq(w2.state.sets, sets)
end)

T.test("attract: a bill that never went out is not refunded", function()
	local w = game()
	spots(w, { false })
	local real = api.cmd.makeJournalBookAssetCmd
	api.cmd.makeJournalBookAssetCmd = function() error("no journal") end
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	api.cmd.makeJournalBookAssetCmd = real
	T.eq(slice(w).job.paid, false)
	T.eq(w.logsWith("BILL NOT SENT"), 1)
	settle(w, 80)
	T.eq(slice(w).last.r, "noplace")
	T.eq(#w.kinds("journal"), 0, "no refund booked")
	T.eq(w.logsWith("nothing refunded (the bill had not gone out)"), 1)
	-- paid: refunded (and an older job without the field is refunded too)
	local w2 = game()
	spots(w2, { false })
	w2.event(EV_ATTRACT, { town = 50, type = "farm" })
	w2.tick()
	T.eq(slice(w2).job.paid, true)
	settle(w2, 80)
	T.eq(#w2.kinds("journal"), 2)
end)

T.test("attract: the town gone while it waits - every draw none, refunded; a spot whose position is unread logged apart", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local asked = 0
	api.engine.util.proposal.makeIndustrySpawnProposal = function() asked = asked + 1; return nil end
	w.entities[50] = nil
	settle(w, 80)
	T.eq(asked, 0, "vanilla is not asked for a town that is gone")
	T.eq(slice(w).last.r, "noplace"); T.eq(slice(w).last.why, "none")
	-- vanilla's spot without a position: counted as none, logged as unread
	local w2 = game()
	api.engine.util.proposal.makeIndustrySpawnProposal = function(tag, town) return { spawn = tag, town = town, constructionsToAdd = {} } end
	w2.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w2, 80)
	T.eq(slice(w2).last.why, "none")
	T.eq(w2.logsWith("round 1: drawn 20, none 0, position unread 20"), 1)
	T.eq(#w2.builds, 0)
end)

T.test("attract: vanilla places one of the type elsewhere during the 2 days - not taken for ours; ours counted when it stands", function()
	local w = game({ buildWorks = false })
	building(w, 801, 50, 0, 0)
	spots(w, { { 600, 0 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = slice(w).job.due
	w.tick()
	T.eq(slice(w).job.phase, "build")
	-- vanilla's own farm far off, right after our send
	w.add(5000, "INDUSTRY", { construction = 5001, level = 1 })
	w.add(5001, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 5000 }),
		transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 9000, 9000, 0, 1 }, params = { seed = 7 },
		depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
	for _ = 1, 3 do w.gameTime = w.gameTime + DAY; w.tick() end
	T.eq(slice(w).job.r.refused, 1, "ours refused, vanilla's not counted")
	-- the next send builds
	w.buildWorks = true
	settle(w, 10)
	T.eq(slice(w).last.r, "attracted")
	T.truthy(slice(w).prev.industry ~= 5000, "the record follows ours")
	local n = notices(w)
	T.truthy(n[#n].industry ~= 5000)
end)


T.test("attract: not a town or a type of another climate - refused, nothing paid", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 100, type = "farm" })
	w.tick()
	T.eq(slice(w).job, nil); T.eq(slice(w).last.r, "failed"); T.eq(#w.kinds("journal"), 0)
	w = game()
	w.event(EV_ATTRACT, { town = 50, type = "rubber_farm" })
	w.tick()
	T.eq(slice(w).job, nil); T.eq(slice(w).last.r, "failed"); T.eq(#w.kinds("journal"), 0)
end)

T.test("attract: a paused game draws nothing; one draw a game day, never two in one", function()
	local w = game({ spawnFails = true })
	spots(w, { false })
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = slice(w).job.due
	w.tick()
	T.eq(w.draws, 1)
	-- the game paused: real seconds go by, the game time does not
	for _ = 1, 10 do w.tick() end
	T.eq(w.draws, 1, "nothing drawn while paused")
	-- less than a day later: still one
	w.gameTime = w.gameTime + DAY * 0.99
	w.tick()
	T.eq(w.draws, 1)
	-- a day after the last draw: the next
	w.gameTime = slice(w).job.lastDraw + DAY
	w.tick()
	T.eq(w.draws, 2)
end)

T.test("attract: nothing found in both rounds - the whole cost back, the reason in the notice", function()
	local w = game()
	spots(w, { false })
	w.gameTime = 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 60)
	T.eq(slice(w).job, nil)
	T.eq(w.draws, 2 * job.DRAWS, "20 draws a round, two rounds")
	T.eq(#w.builds, 0)
	local j = w.kinds("journal")
	T.eq(#j, 2); T.eq(j[1].entry.amount, -500000); T.eq(j[2].entry.amount, 500000, "refunded in full")
	T.eq(slice(w).last.r, "noplace"); T.eq(slice(w).last.why, "none")
	T.eq(w.logsWith("round 1: drawn 20, none 20"), 1); T.eq(w.logsWith("round 2: drawn 20, none 20"), 1)
	T.eq(w.logsWith("nothing built (most draws: none; none 40, near 0, refused 0), refunded 500,000"), 1)
	local n = notices(w)
	T.eq(#n, 1); T.eq(n[1].kind, "failed"); T.eq(n[1].reason, "none"); T.eq(n[1].cost, 500000)
	-- the next can be applied for at once (a failure starts no wait)
	spots(w, { { 1500, -2300 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 5)
	T.eq(slice(w).last.r, "attracted")
	T.eq(#w.kinds("journal"), 3)
end)

T.test("attract: the refund is what was paid, whatever the costs say by then", function()
	local w = game()
	spots(w, { false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	-- the base amount changed under it (as a price index moving would)
	w.modParams = { industry_closure__close_cost = 3 }
	settle(w, 60)
	local j = w.kinds("journal")
	T.eq(j[#j].entry.amount, 500000)
end)

T.test("attract: built after it was refused costs nothing more; built is never refunded", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = slice(w).job.due
	w.tick()
	T.eq(#w.builds, 1)
	-- one day: not yet refused
	w.gameTime = w.gameTime + DAY
	w.tick()
	T.eq(slice(w).job.phase, "build")
	-- two days after it was sent: refused, the next draw at once
	w.buildWorks = true
	w.gameTime = slice(w).job.sentAt + job.BUILD_DAYS * DAY
	w.tick()
	T.eq(#w.builds, 2)
	T.eq(slice(w).job.fails.refused, 1)
	w.tick()
	T.eq(slice(w).last.r, "attracted")
	T.eq(#w.kinds("journal"), 1, "no refund once built")
end)

T.test("attract: refused six times a round, two rounds - refunded, the reason is the collisions", function()
	local w = game({ buildWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 80)
	T.eq(slice(w).job, nil)
	T.eq(#w.builds, 2 * job.SENDS, "six builds a round")
	T.eq(slice(w).last.why, "refused")
	T.eq(w.logsWith("round 1: drawn 6, none 0, position unread 0, near 0, nearer another town 0, in the band 6, refused 6"), 1)
	local n = notices(w)
	T.eq(n[#n].reason, "refused")
	local j = w.kinds("journal")
	T.eq(j[#j].entry.amount, 500000)
end)

T.test("band: too near any town's buildings is dropped; nearer another town only in the first round", function()
	local w = game()
	w.add(60, "TOWN", {})
	-- the town's buildings around (0, 0); a neighbour's at (3000, 0)
	building(w, 801, 50, 0, 0)
	building(w, 802, 50, 100, 0)
	building(w, 803, 60, 3000, 0)
	-- near the town, near the neighbour, nearer the neighbour (1,400 m to
	-- 1,500 m), then in the band
	spots(w, { { 300, 0 }, { 2700, 0 }, { 1600, 0 }, { 600, 0 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 10)
	T.eq(slice(w).last.r, "attracted")
	T.eq(w.draws, 4)
	T.eq(#w.builds, 1, "only the spot in the band is built on")
	T.eq(w.builds[1].p.constructionsToAdd[1].transf[13], 600)
	T.eq(w.logsWith("round 1: drawn 4, none 0, position unread 0, near 2, nearer another town 1, in the band 1"), 1)
	-- the buildings read once a round, not every draw
	T.eq(w.mapCalls, 1)
end)

T.test("band: the second round drops the outer limit, keeps the inner one", function()
	local w = game()
	w.add(60, "TOWN", {})
	building(w, 801, 50, 0, 0)
	building(w, 803, 60, 0, 9000)
	-- nearer the neighbour every time (5,000 m to 4,000 m): round 1 builds
	-- nothing, round 2 builds the first
	spots(w, { { 0, 5000 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 60)
	T.eq(slice(w).last.r, "attracted")
	T.eq(w.draws, job.DRAWS + 1)
	T.eq(w.logsWith("round 1: drawn 20, none 0, position unread 0, near 0, nearer another town 20"), 1)
	T.eq(w.mapCalls, 2, "read again for the second round")
	-- near every time: both rounds drop it, the reason is "near"
	w = game()
	building(w, 801, 50, 0, 0)
	spots(w, { { 0, 100 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 60)
	T.eq(slice(w).last.r, "noplace"); T.eq(slice(w).last.why, "near")
	T.eq(#w.builds, 0)
end)

T.test("band: pure - the limits' edges, a town without points, an unreadable spot", function()
	local pts = { [1] = { { x = 0, y = 0 } }, [2] = { { x = 5000, y = 0 } } }
	T.eq(band.judge(399.9, 0, pts, 1), "near")
	T.eq(band.judge(400, 0, pts, 1), "in", "the inner limit itself is in")
	-- the town's buildings nearer than the neighbour's: in, however far
	T.eq(band.judge(2499.9, 0, pts, 1), "in")
	T.eq(band.judge(-9000, 0, pts, 1), "in", "no fixed distance any more")
	T.eq(band.judge(2500.1, 0, pts, 1), "far")
	T.eq(band.judge(2500.1, 0, pts, 1, false), "in", "no outer limit")
	-- the neighbour's buildings count for the inner limit, before the outer
	T.eq(band.judge(4700, 0, pts, 1, false), "near")
	T.eq(band.judge(4700, 0, pts, 1), "near", "the inner limit first")
	T.eq(band.judge(300, 0, pts, 1), "near", "the town's own inner limit first")
	-- no points of the town: no outer limit; none at all: nothing limits
	T.eq(band.judge(9000, 0, { [2] = { { x = 0, y = 0 } } }, 1), "in")
	T.eq(band.judge(10, 0, {}, 1), "in")
	T.eq(band.judge(10, 0, nil, 1), "in")
	-- never built on blindly
	T.eq(band.judge(nil, 0, pts, 1), "near"); T.eq(band.judge(0 / 0, 0, pts, 1), "near")
	-- the numbers
	T.eq(band.INNER, 400); T.eq(band.OUTER, nil, "no fixed outer limit (D-20261211-07)")
	local own, any = band.distances(3000, 0, pts, 1)
	T.eq(own, 3000); T.eq(any, 2000)
end)

T.test("band: pure - the outer limit is the town being the nearest (D-20261211-07)", function()
	-- the test game's spot (E-20261211-spawn-n3): 2,253 m from the town's
	-- buildings, 2,243 m from the neighbour's
	local pts = { a = { { x = 0, y = 0 } }, b = { { x = 4496, y = 0 } } }
	T.eq(band.judge(2253, 0, pts, "a"), "far", "the neighbour a little nearer: out in the first round")
	T.eq(band.judge(2253, 0, pts, "a", false), "in", "the same spot in the second round")
	T.eq(band.judge(2253, 0, pts, "b"), "in", "and it is the neighbour's edge")
	-- the town the nearest: in, at any distance
	T.eq(band.judge(2243, 0, pts, "a"), "in")
	-- one town only: nothing to be nearer
	T.eq(band.judge(0, 50000, { a = { { x = 0, y = 0 } } }, "a"), "in")
	-- the town's buildings unread (no point): no outer limit
	T.eq(band.judge(2253, 0, { a = {}, b = { { x = 4496, y = 0 } } }, "a"), "in")
	T.eq(band.judge(3000, 0, { b = { { x = 4496, y = 0 } } }, "a"), "in")
	-- the other towns without points do not count
	T.eq(band.judge(2253, 0, { a = { { x = 0, y = 0 } }, b = {}, c = { { x = "x" } } }, "a"), "in")
	-- the same distance: the town is not nearer, so out (strictly smaller)
	T.eq(band.judge(2248, 0, pts, "a"), "far")
	T.eq(band.judge(2248, 0, pts, "a", false), "in")
	-- the nearest of the town's several buildings counts
	local many = { a = { { x = 0, y = 0 }, { x = 2000, y = 0 } }, b = { { x = 4496, y = 0 } } }
	T.eq(band.judge(2600, 0, many, "a"), "in")
	-- the inner limit comes first: within 400 m of the town is near, not in
	T.eq(band.judge(4200, 0, pts, "b"), "near")
	T.eq(band.judge(4200, 0, pts, "a"), "near", "near before far")
	-- a third town nearer than the town though the neighbour is not
	local three = { a = { { x = 0, y = 0 } }, b = { { x = 9000, y = 0 } }, c = { { x = 2500, y = 1000 } } }
	T.eq(band.judge(2000, 0, three, "a"), "far")
	T.eq(band.judge(-2000, 0, three, "a"), "in")
end)

T.test("band: the town's points - each building's box middle, the town's own middle without buildings", function()
	local w = game()
	w.add(60, "TOWN", {})
	w.components[60].BOUNDING_VOLUME = { bbox = { min = { x = 90, y = 90 }, max = { x = 110, y = 110 } } }
	building(w, 801, 50, 10, 20)
	-- a building whose box cannot be read is left out
	w.add(802, "TOWN_BUILDING", {})
	table.insert(w.townBuildings[50], 802)
	local pts, n = world.townPoints()
	T.eq(#pts[50], 1); T.eq(pts[50][1].x, 10); T.eq(pts[50][1].y, 20)
	T.eq(#pts[60], 1); T.eq(pts[60][1].x, 100)
	T.eq(n, 2)
	-- the map unreadable: every town by its middle (50 has none: no point)
	api.engine.system.townBuildingSystem.getTown2BuildingMap = function() error("std::exception") end
	pts = world.townPoints()
	T.eq(#pts[50], 0); T.eq(#pts[60], 1)
end)

T.test("job: pure - the round's limits, the build's days, a failure's reason", function()
	local got = {}
	local env = {
		draw = function() return { x = 1, y = 1 } end,
		judge = function() return got.verdict or "in" end,
		send = function() return got.send ~= false end,
		built = function() return got.built end,
	}
	local j = job.new({ town = 1 }, 0, 10, function(a) return a end)
	T.eq(#job.advance(j, 299, env), 0, "a day short of the wait")
	local ev = job.advance(j, 300, env)
	T.eq(ev[1].kind, "due"); T.eq(ev[2].kind, "sent"); T.eq(j.phase, "build")
	-- 1.99 days: not refused; 2 days: refused and the next draw at once
	T.eq(#job.advance(j, 319.9, env), 0)
	ev = job.advance(j, 320, env)
	T.eq(ev[1].kind, "refused"); T.eq(ev[2].kind, "sent"); T.eq(j.r.sent, 2)
	got.built = 77
	ev = job.advance(j, 325, env)
	T.eq(ev[1].kind, "built"); T.eq(ev[1].industry, 77); T.near(ev[1].days, 0.5); T.eq(j.phase, "built")
	T.eq(#job.advance(j, 9999, env), 0, "nothing after it is built")
	-- a send that does not go out counts as refused, the round still ends
	j = job.new({}, 0, 10, function(a) return a end)
	got = { send = false }
	for t = 300, 300 + 10 * (job.SENDS - 1), 10 do job.advance(j, t, env) end
	T.eq(j.round, 2, "six builds end the round"); T.eq(j.fails.refused, job.SENDS)
	-- the reason: the most draws, a tie to the one the player can act on
	T.eq(job.reason({ none = 3, near = 2, refused = 1 }), "none")
	T.eq(job.reason({ none = 2, near = 2, refused = 1 }), "near")
	T.eq(job.reason({ none = 2, near = 2, refused = 2 }), "refused")
	T.eq(job.reason({}), "refused")
	T.eq(job.reason(nil), "refused")
	-- odd input
	T.eq(#job.advance(nil, 1, env), 0); T.eq(#job.advance(j, nil, env), 0); T.eq(#job.advance(j, 1, nil), 0)
end)

T.test("job: the dialog's days in a slower calendar", function()
	T.eq(job.shownDays(30, 4000, { day = 4000 }), 30)
	T.eq(job.shownDays(30, 4000, { day = 8000 }), 15)
	T.eq(job.shownDays(45, 4000, { day = 2000 }), 90)
	T.eq(job.shownDays(30, 4000, nil), 30)
	T.eq(job.shownDays(1, 4000, { day = 1e9 }), 1, "never 0 days")
end)

T.test("newIndustry: a new one of the type at the spot; another of vanilla's elsewhere is not ours; unreadable spot takes the first", function()
	local w = game()
	-- a farm stands already, and goes while ours is built (a vanilla closure)
	w.add(900, "INDUSTRY", { construction = 901, level = 1 })
	w.add(901, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 900 }), depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
	local before = world.idsOfType("farm")
	w.entities[900] = nil; w.byType.INDUSTRY[900] = nil
	T.eq(world.newIndustry("farm", before, 1500, -2300), nil)
	-- vanilla places a farm far away: not ours
	w.add(950, "INDUSTRY", { construction = 951, level = 1 })
	w.add(951, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 950 }), depots = T.mock.userdata({}),
		townBuildings = T.mock.userdata({}), transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 9000, 9000, 0, 1 } })
	T.eq(world.newIndustry("farm", before, 1500, -2300), nil)
	-- ours, within 50 m of the spot
	w.add(960, "INDUSTRY", { construction = 961, level = 1 })
	w.add(961, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 960 }), depots = T.mock.userdata({}),
		townBuildings = T.mock.userdata({}), transf = { 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 1510, -2290, 40, 1 } })
	local id, unsure = world.newIndustry("farm", before, 1500, -2300)
	T.eq(id, 960); T.eq(unsure, false)
	-- no spot known: the first new one, said so
	id, unsure = world.newIndustry("farm", before, nil, nil)
	T.eq(id, 950); T.eq(unsure, true)
end)

T.test("attract: built while a closure runs - the closure is still billed", function()
	local w = game({ removeWorks = false })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = slice(w).job.due
	w.event(EV_CLOSE, { industry = 100 })
	w.tick()
	T.eq(slice(w).busy.k, "close")
	-- the farm is built on this look; the closure's removal happens now
	w.entities[200] = nil
	w.tick()
	T.eq(slice(w).job, nil)
	w.tick()
	T.eq(slice(w).recent[#slice(w).recent].r, "closed")
	T.eq(#w.kinds("journal"), 2, "the attraction paid, the closure billed")
end)

T.test("attract: the search waits between a build's pre and post event", function()
	local w = game()
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	w.gameTime = slice(w).job.due
	w.event("onPreBuildProposal", {})
	T.eq(slice(w).inBuild, nil, "nothing sent during the wait: no state write")
	-- searching: held
	slice(w).job.phase = "search"
	w.state.data.f.industry_closure.job.phase = "search"
	w.event("onPreBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 0)
	w.event("onPostBuildProposal", {})
	w.tick()
	T.eq(#w.builds, 1)
end)

T.test("settings: no attraction share of 1/2, default 1/4", function()
	local p = f.params[2]
	for _, v in ipairs(p.values) do T.truthy(v.value <= 0.25, tostring(v.value)) end
	T.eq(p.values[p.default].value, 0.25)
end)

------------------------------------------------------------------------
-- GUI quotes and the result
------------------------------------------------------------------------

T.test("quote: closure cost, money check, why not", function()
	local w = game({ level = 2 })
	local q = w.gui(EV_QUOTE_CLOSE, { industry = 100 })
	T.eq(q.ok, true); T.eq(q.cost, 4000000); T.eq(q.costText, "4,000,000"); T.eq(q.enough, true)
	T.eq(q.name, "e100")
	T.inLanguage("de", function()
		T.eq(w.gui(EV_QUOTE_CLOSE, { industry = 100 }).costText, "4.000.000", "without the game's format: the player's language")
	end)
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
		-- enabled for its tooltip (the game shows none over a disabled
		-- one), greyed by the class disabled, its text disabled
		T.eq(got.buttons[1].meta.enabled, true, step .. ": enabled for its tooltip")
		T.truthy(hasClass(got.buttons[1], "disabled"), step .. ": greyed")
		T.eq(got.buttons[1].content.meta.enabled, false, step)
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
-- the next attraction's time limit (vanilla's marketing campaign's 5
-- years, D-20261117-10, kept by D-20261128-07)
------------------------------------------------------------------------

local cooldown = require "hummer_age_of_mobility::/features/industry_closure/cooldown.lua"
-- vanilla's marketing permit: 5 * 4 * 365.25 game seconds
local LEN = 7305000
local pace = require "hummer_age_of_mobility::/features/industry_closure/pace.lua"

T.test("cooldown: vanilla's marketing permit (5 default years) is the next attraction's time limit; the setting's default from pace", function()
	T.eq(cooldown.MS, LEN)
	-- 5 years at the default calendar speed (a day 4000 ms, 365.25 a year)
	T.eq(cooldown.MS, 5 * 365.25 * 4000)
	T.eq(pace.CAP_MS, cooldown.MS)
	T.eq(pace.CAP_MS, pace.CAP_YEARS * 365.25 * 4000, "the texts' years and the ms agree")
	-- the old cooldown's setting is gone; the next attraction's in its place
	local p = f.params[3]
	T.eq(p.key, "attract_ship_years")
	T.eq(#f.params, 3)
	T.eq(#p.values, 4)
	T.eq(p.values[1].value, 2); T.eq(p.values[4].value, 5)
	T.eq(p.values[p.default].value, pace.DEFAULT_YEARS, "the default read from pace")
end)

-- one attraction applied for at game time `at` and built (settle: the
-- wait and the search); w.gameTime stays where it was built
local function attracted(opts, at)
	local w = game(opts)
	w.gameTime = at or 1000
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	settle(w, 5)
	T.eq(slice(w).last.r, "attracted")
	return w
end

-- the last attracted industry's readings, set by the test (world's engine
-- side, restored after fn)
local function withShipping(cap, shipped, fn)
	local savedC, savedS = world.capacityOf, world.shippedOf
	world.capacityOf = function() return cap.v end
	world.shippedOf = function() return shipped.v end
	local ok, err = pcall(fn)
	world.capacityOf, world.shippedOf = savedC, savedS
	T.truthy(ok, tostring(err))
end

-- a game month later (the mock's month: 100 ms), one look
local function month(w, n)
	for _ = 1, n or 1 do
		w.gameTime = w.gameTime + 100
		w.tick()
	end
end

T.test("next: the first asks nothing; then 4 years of the capacity shipped open the next one", function()
	local cap, shipped = { v = 100 }, { v = 1200 }
	withShipping(cap, shipped, function()
		local w = attracted(nil, 1000)
		local p = slice(w).prev
		T.eq(p.industry, 1000); T.eq(p.seed, 10000); T.eq(p.tag, "farm"); T.eq(p.town, 50); T.eq(p.name, "e50")
		T.eq(p.capacity, 100); T.eq(p.shipped, 0); T.eq(p.at, w.gameTime)
		w.add(60, "TOWN", {})
		-- three months of 100 shipped: 300 of 400
		month(w, 3)
		T.near(slice(w).prev.shipped, 300, 1e-6)
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.eq(slice(w).last.r, "gated"); T.eq(slice(w).job, nil); T.eq(#w.kinds("journal"), 1, "nothing paid")
		T.eq(w.logsWith("has shipped 300 of 400"), 1)
		T.eq(slice(w).month_summary.v.cooldown, 1)
		local q = w.gui(EV_QUOTE_TOOL, { town = 60, type = "coal_mine" })
		T.eq(q.ok, false); T.eq(q.gated, true)
		T.eq(q.reasons[1], "Next attraction: 100 more shipped from the Farm in e50, or from ?")
		-- the fourth month: open
		month(w, 1)
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 60, type = "coal_mine" }).ok, true)
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.truthy(slice(w).job)
	end)
end)

T.test("next: shipping nothing, open 5 years after it was built, not before", function()
	withShipping({ v = 100 }, { v = 0 }, function()
		local w = attracted(nil, 1000)
		local at = slice(w).prev.at
		w.add(60, "TOWN", {})
		w.gameTime = at + LEN - 1
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.eq(slice(w).last.r, "gated")
		w.gameTime = at + LEN
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.truthy(slice(w).job)
	end)
end)

T.test("next: followed through a rebuild by its seed; gone (closed), the next is free", function()
	withShipping({ v = 100 }, { v = 120 }, function()
		local w = attracted(nil, 1000)
		-- a rebuild: new industry and construction ids, the same seed
		w.entities[1000] = nil; w.byType.INDUSTRY[1000] = nil
		w.add(1100, "INDUSTRY", { construction = 1101, level = 1 })
		w.add(1101, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 1100 }), params = { seed = 10000 },
			depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
		month(w, 1)
		T.eq(slice(w).prev.industry, 1100); T.eq(slice(w).prev.gone, nil)
		T.near(slice(w).prev.shipped, 10, 1e-6)
		-- another farm with another seed does not stand in for it
		w.entities[1100] = nil; w.byType.INDUSTRY[1100] = nil
		w.add(1200, "INDUSTRY", { construction = 1201, level = 1 })
		w.add(1201, "CONSTRUCTION", { fileName = FARM, industries = T.mock.userdata({ 1200 }), params = { seed = 5 },
			depots = T.mock.userdata({}), townBuildings = T.mock.userdata({}) })
		month(w, 1)
		T.eq(slice(w).prev.gone, true)
		T.eq(w.logsWith("is gone, the next attraction is free"), 1)
		w.add(60, "TOWN", {})
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.truthy(slice(w).job)
		-- gone stays gone: no more monthly looks
		local n = #w.logs
		month(w, 2)
		T.eq(w.logsWith("is gone"), 1)
		T.truthy(#w.logs >= n)
	end)
end)

T.test("next: the industries unreadable - not taken for gone; a failed attraction leaves the last one as it was", function()
	withShipping({ v = 100 }, { v = 0 }, function()
		local w = attracted(nil, 1000)
		local saved = world.idsOfType
		w.entities[1000] = nil
		world.idsOfType = function() error("std::exception") end
		month(w, 1)
		world.idsOfType = saved
		T.eq(slice(w).prev.gone, nil)
		-- 5 years on, a second attraction fails: the record is the first one's
		local at = slice(w).prev.at
		w.entities[1000] = true
		w.gameTime = at + LEN
		spots(w, { false })
		w.add(60, "TOWN", {})
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		settle(w, 60)
		T.eq(slice(w).last.r, "noplace")
		T.eq(slice(w).prev.at, at); T.eq(slice(w).prev.industry, 1000)
		-- and the next goes at once (the time limit is still past)
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.truthy(slice(w).job)
	end)
end)

T.test("next: pure - counts what was shipped as it is, the capacity only sets the need; the edges", function()
	local p = pace.new({ industry = 1, at = 0, capacity = 100 })
	T.eq(pace.need(p, 4), 400); T.eq(pace.need(p, nil), 400, "the default 4 years")
	-- shipped above the capacity (a boost, a booster) counts in full
	pace.credit(p, 200, 12)
	T.eq(p.shipped, 200)
	T.eq(pace.state(p, 1, 4).open, false); T.eq(pace.state(p, 1, 4).left, 200)
	pace.credit(p, 200, 12)
	local st = pace.state(p, 1, 4)
	T.eq(st.open, true); T.eq(st.why, "shipped")
	-- the spec's table: at the capacity x the boost, the years to the next
	for _, row in ipairs({ { 1, 4 }, { 1.25, 3.2 }, { 1.5, 4 / 1.5 }, { 2, 2 }, { 2.5, 1.6 }, { 4, 1 } }) do
		local q = pace.new({ at = 0, capacity = 100 })
		local months = 0
		while not pace.state(q, 1, 4).open and months < 100 do
			pace.credit(q, 100 * row[1], 1)
			months = months + 1
		end
		T.eq(months, math.ceil(row[2] * 12 - 1e-9), "boost x" .. row[1])
	end
	-- one short: still closed, 1 left; a fraction short counts as 1
	local q = pace.new({ at = 0, capacity = 100 })
	q.shipped = 399.5
	T.eq(pace.state(q, 1, 4).left, 1)
	q.shipped = 400
	T.eq(pace.state(q, 1, 4).open, true)
	-- the time limit: the old cooldown's 5 default years
	T.eq(pace.CAP_MS, LEN)
	T.eq(pace.state(pace.new({ at = 10 }), 10 + LEN - 1, 4).open, false)
	T.eq(pace.state(pace.new({ at = 10 }), 10 + LEN, 4).why, "time")
	-- capacity unknown: the time only, no count to show
	local u = pace.new({ at = 10 })
	T.eq(pace.need(u, 4), nil); T.eq(pace.state(u, 11, 4).left, nil); T.eq(pace.state(u, 11, 4).open, false)
	pace.credit(u, 1e9, 12)
	T.eq(pace.state(u, 11, 4).open, false)
	-- first, gone, unreadable time
	T.eq(pace.state(nil, 1, 4).why, "first")
	T.eq(pace.state({ gone = true, at = 10 }, 11, 4).why, "gone")
	T.eq(pace.state(pace.new({ at = 10 }), nil, 4).open, true)
	-- a long gap is credited a year at most; odd readings add nothing
	local g = pace.new({ at = 0, capacity = 100 })
	T.eq(pace.credit(g, 120, 40), 120)
	T.eq(pace.credit(g, nil, 1), 0); T.eq(pace.credit(g, -5, 1), 0); T.eq(pace.credit(g, 10, 0), 0); T.eq(pace.credit(nil, 10, 1), 0)
	T.eq(pace.new({ capacity = 0 }).capacity, nil)
end)

T.test("next: the capacity unread - the reason gives the date only, no count", function()
	withShipping({ v = nil }, { v = 0 }, function()
		local w = attracted(nil, 1000)
		w.add(60, "TOWN", {})
		local q = w.gui(EV_QUOTE_TOOL, { town = 60, type = "coal_mine" })
		T.eq(q.gated, true)
		T.eq(q.reasons[1], "Next attraction: from ?", "the mock has no calendar: ?")
		T.eq(q.reasons[1]:find("more shipped", 1, true), nil)
	end)
end)

T.test("numbers: the texts' days and years come from job and pace; the mod.io text agrees", function()
	local desc = f.description
	local lo, hi = job.WAIT_DAYS[1], job.WAIT_DAYS[2]
	T.truthy(desc.ja:find(lo .. "〜" .. hi .. " 日", 1, true)); T.truthy(desc.en:find(lo .. "-" .. hi .. " days", 1, true))
	T.truthy(desc.ja:find("建ってから " .. pace.CAP_YEARS .. " 年たつと", 1, true))
	T.truthy(desc.en:find("attracted " .. pace.CAP_YEARS .. " years after", 1, true))
	T.truthy(desc.ja:find("初期設定 " .. pace.DEFAULT_YEARS .. " 年", 1, true))
	local tip = f.params[3].tooltip
	T.truthy(tip.ja:find("建ってから " .. pace.CAP_YEARS .. " 年たつ前でも", 1, true))
	local function read(path)
		local fh = assert(io.open(path, "rb"))
		local t = fh:read("*a")
		fh:close()
		return t
	end
	local docs = read(T.root .. "/docs/modio_description.md")
	T.truthy(docs:find("about " .. lo .. " to " .. hi .. " days", 1, true))
	T.truthy(docs:find(lo .. "〜" .. hi .. " 日ほどで", 1, true))
	T.truthy(docs:find("attract the next one after " .. pace.CAP_YEARS .. " years,", 1, true))
	T.truthy(docs:find("次の誘致は、" .. pace.CAP_YEARS .. "年待つか", 1, true))
	-- the AoM window's rows
	local tabs = read(T.root .. "/content/features/aom_window/tabs.lua")
	T.eq(tabs:find("30〜45", 1, true), nil, "no number written out")
end)

T.test("attract: a refused application after the confirmation (busy, gated) says why in the log", function()
	withShipping({ v = 100 }, { v = 0 }, function()
		local w = attracted(nil, 1000)
		w.add(60, "TOWN", {})
		w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
		w.tick()
		T.eq(slice(w).last.r, "gated")
		T.eq(w.logsWith("near e60 (town 60): the last one (farm near e50) has shipped 0 of 400"), 1)
		T.eq(w.logsWith("nothing paid"), 1)
	end)
end)

T.test("next: kept when the feature is switched off and on again, and so is the attraction under way", function()
	withShipping({ v = 100 }, { v = 0 }, function()
		local w = attracted(nil, 1000)
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.modParams = { industry_closure = 1 }
		w.tick()
		T.truthy(slice(w).prev); T.eq(slice(w).queue, nil)
		w.modParams = {}
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		T.eq(slice(w).last.r, "gated")
	end)
end)

T.test("cooldown: the calendar's spans (the dialog's days in a slower calendar)", function()
	-- the default calendar: a day 4000 ms, a year 1461000, a month a twelfth
	local sp = cooldown.spans(4000, function(m) return m * 365.25 end, function(m) return m * 365.25 / 12 end, 1461000)
	T.eq(sp.year, 1461000); T.eq(sp.month, 121750); T.eq(sp.day, 4000)
	-- a stopped calendar (0) or none readable: the default year
	local def = cooldown.spans(0, nil, nil, 1461000)
	T.eq(def.year, 1461000); T.eq(def.day, 4000)
	T.eq(cooldown.spans(nil, nil, nil, nil).day, 4000)
	-- 30-45 default days in a calendar twice as slow: 15-23
	local slow = cooldown.spans(8000, nil, nil, 1461000)
	T.eq(job.shownDays(30, 4000, slow), 15); T.eq(job.shownDays(45, 4000, slow), 23)
	T.eq(job.shownDays(30, 4000, sp), 30); T.eq(job.shownDays(30, nil, sp), 30); T.eq(job.shownDays(nil, 4000, sp), nil)
end)

T.test("e2e skip: the wait and the next attraction's time limit skipped with the tools on; refused off", function()
	local w = game({ names = { "industry_closure", "dev_tests" }, modParams = { dev_tests = 2 } })
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(slice(w).job.phase, "wait")
	w.event("industry_closure.attract_skip", { wait = true })
	T.eq(slice(w).job.due, w.gameTime)
	T.eq(w.logsWith("test skip wait"), 1)
	w.tick()
	T.eq(slice(w).job.phase, "build", "the search starts on the next look")
	settle(w, 5)
	T.eq(slice(w).job, nil)
	T.eq(slice(w).last.r, "attracted")
	-- the next is gated; the skip opens it
	w.add(60, "TOWN", {})
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.eq(slice(w).last.r, "gated")
	w.event("industry_closure.attract_skip", { gate = true })
	T.eq(w.logsWith("test skip gate"), 1)
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.truthy(slice(w).job)
	-- nothing to skip: said so
	w.event("industry_closure.attract_skip", {})
	T.eq(w.logsWith("nothing to skip"), 1)
	-- the tools off: refused, nothing changed
	local w2 = game()
	w2.event(EV_ATTRACT, { town = 50, type = "farm" })
	w2.tick()
	local due = slice(w2).job.due
	w2.event("industry_closure.attract_skip", { wait = true, gate = true })
	T.eq(slice(w2).job.due, due)
	T.eq(w2.logsWith("test skip"), 0)
end)

T.test("next: closures never wait", function()
	local w = attracted(nil, 1000)
	w.event(EV_CLOSE, { industry = 100 })
	w.tick(); w.tick()
	T.eq(slice(w).last.r, "closed")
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
	T.eq(got.buttons[1].meta.enabled, true, "enabled for its tooltip")
	T.truthy(hasClass(got.buttons[1], "disabled"))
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
-- the town window's line while an attraction is under way (D-20261128-07)
------------------------------------------------------------------------

local BANNER = "hummer_age_of_mobility::/features/industry_closure/town_banner.script"
local EV_BANNER = "industry_closure.town_banner"

T.test("banner: the plugin res on the town window's extension point, right under base's notifications", function()
	local env = setmetatable({}, { __index = _G })
	assert(loadfile(T.root .. "/content/features/industry_closure/town_banner.res.lua", "t", env))()
	local d = env.data()
	T.eq(d.type, "react-plugin ::TownEowExtensionPoint")
	T.eq(d.data.filePath, BANNER .. "@AoM_AttractTownBanner")
	T.eq(d.data.order, 1, "after base's NotificationPlugin (0), before the level (10)")
end)

T.test("banner: the GUI script answers the attraction's town only, while it is under way", function()
	local w = game()
	w.add(60, "TOWN", {})
	T.eq(w.gui(EV_BANNER, { town = 50 }), nil, "none under way")
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	T.eq(w.gui(EV_BANNER, { town = 50 }).text, "Attracting: Farm")
	T.eq(w.gui(EV_BANNER, { town = 60 }), nil, "another town: nothing")
	T.eq(w.gui(EV_BANNER, nil), nil); T.eq(w.gui(EV_BANNER, { town = "x" }), nil)
	-- built: gone
	settle(w, 5)
	T.eq(w.gui(EV_BANNER, { town = 50 }), nil)
	-- failed and refunded: gone too
	spots(w, { false })
	w.gameTime = slice(w).prev.at + LEN
	w.event(EV_ATTRACT, { town = 60, type = "coal_mine" })
	w.tick()
	T.truthy(w.gui(EV_BANNER, { town = 60 }) ~= nil)
	settle(w, 60)
	T.eq(slice(w).last.r, "noplace")
	T.eq(w.gui(EV_BANNER, { town = 60 }), nil)
end)

T.test("banner check (E-20261128-08): with the tools on the answer says dev, the first ask is logged once, the state event tells what was asked", function()
	local w = game({ names = { "industry_closure", "dev_tests" }, modParams = { dev_tests = 2 } })
	w.add(60, "TOWN", {})
	w.event(EV_ATTRACT, { town = 50, type = "farm" })
	w.tick()
	local gs = T.worker(w.names, w)
	local function ask(name, p)
		if not w.subscribed(name) then return nil end
		return gs.guiHandleEvent(nil, w.state, w.guiState, "", ID, name, p)
	end
	local a = ask(EV_BANNER, { town = 50 })
	T.eq(a.text, "Attracting: Farm"); T.eq(a.dev, true)
	local b = ask(EV_BANNER, { town = 60 })
	T.eq(b.text, nil, "another town: no line"); T.eq(b.dev, true, "but an answer, for the plugin's log")
	T.eq(w.logsWith("town banner: first ask from the town window (the plugin is loaded): town 50 (number), job town 50, line shown"), 1)
	T.eq(w.logsWith("town banner: first ask"), 1, "once")
	local st = ask("industry_closure.banner_state", {})
	T.eq(st.asked, 2); T.eq(st.lastTown, 60); T.eq(st.lastAnswer, nil)
	T.eq(st.jobTown, 50); T.eq(st.jobTownType, "number"); T.eq(st.phase, "wait")
	-- tools off: as before (no answer for another town, no state, no log)
	local w2 = game()
	w2.event(EV_ATTRACT, { town = 50, type = "farm" })
	w2.tick()
	T.eq(w2.gui(EV_BANNER, { town = 50 }).dev, nil)
	T.eq(w2.gui(EV_BANNER, { town = 51 }), nil)
	T.eq(w2.gui("industry_closure.banner_state", {}), nil)
	T.eq(w2.logsWith("town banner"), 0)
end)

T.test("banner check: the plugin's first read per town logged once with the tools on; the test event's line has both sides", function()
	local probe = require "hummer_age_of_mobility::/features/industry_closure/banner_probe.lua"
	probe._reset()
	local said = {}
	local oldLog = log
	log = { message = function(m) said[#said + 1] = m end }
	local ok, err = pcall(function()
		T.eq(probe.line(nil), "town banner state: plugin not loaded reads 0 last read none ; GUI script: no answer")
		probe.loaded()
		probe.read(50, nil, false)
		T.eq(#said, 0, "tools off: nothing logged")
		probe.read(50, "Attracting: Farm", true)
		probe.read(50, "Attracting: Farm", true)
		probe.read(60, nil, true)
		T.eq(#said, 2, "town 50 once (the off read before it did not count), town 60 once")
		T.truthy(said[1]:find("town banner first read: town 50 (number), line shown: Attracting: Farm", 1, true), said[1])
		T.truthy(said[2]:find("town 60 (number), line none", 1, true))
		probe.read(61, nil, true)
		local line = probe.line({ asked = 3, lastTown = 61, jobTown = 50, jobTownType = "number", phase = "search" })
		T.truthy(line:find("plugin loaded reads 5 last read 61 -> none", 1, true), line)
		T.truthy(line:find("GUI script: asked 3, last town asked 61, answered none, job town 50 (number), phase search", 1, true), line)
		api.gui = { fireGuiScriptEvent = function(id, name) T.eq(name, "industry_closure.banner_state"); return { asked = 1 } end }
		T.truthy(probe.report():find("asked 1", 1, true))
		T.truthy(said[#said]:find("[AgeOfMobility] industry_closure: town banner state:", 1, true))
	end)
	log = oldLog
	probe._reset()
	if not ok then error(err, 0) end
end)

T.test("banner: the GUI script's tick a react event every few seconds", function()
	local w = game()
	local fired = {}
	local t = 5000
	api.util.getApplicationTime = function() return t end
	api.gui = { fireReactEvent = function(name) fired[#fired + 1] = name end }
	local gs = T.worker(w.names, w)
	gs.guiUpdate(nil, w.state, w.guiState)
	gs.guiUpdate(nil, w.state, w.guiState)
	local n = 0
	for _, f in ipairs(fired) do if f == "industry_closure.tick" then n = n + 1 end end
	T.eq(n, 1)
	t = t + 4
	gs.guiUpdate(nil, w.state, w.guiState)
	n = 0
	for _, f in ipairs(fired) do if f == "industry_closure.tick" then n = n + 1 end end
	T.eq(n, 2)
end)

T.test("banner: empty until the answer, then one line in a classed Component under a layout; no API in the render", function()
	local w = game()
	local B = T.mock.builtin()
	local R = { mounts = {}, handlers = {}, plugins = {} }
	R.RegisterPluginRecipe = function(ext, name, fn) R.plugins[#R.plugins + 1] = { ext = ext, name = name }; R.fn = fn; return name end
	local st = {}
	R.useState = function(v)
		st.v = st.v == nil and v or st.v
		return { old = function() return st.v end, set = function(_, x) st.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.handlers[name] = fn end
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B.b
	w.modules["/gui/entity_window/town/town_eow.script.tl"] = { TownEowExtensionPoint = "TEOW" }
	local answer = nil
	local reads = 0
	api.gui = { fireGuiScriptEvent = function(id, name, p) reads = reads + 1; T.eq(id, ID); T.eq(name, EV_BANNER); T.eq(p.town, 50); return answer end }
	local exported = T.mock.useFn(BANNER .. "@_read")
	T.truthy(exported ~= nil)
	T.eq(R.plugins[1].ext, "TEOW"); T.eq(R.plugins[1].name, "AoM_AttractTownBanner")
	local node = R.fn({ entityId = 50 })
	T.eq(reads, 0, "not in the render")
	local tree = B.tree(node)
	T.eq(tree.w, "BoxLayout"); T.eq(#(tree.children or {}), 0, "empty: no height")
	for _, m in ipairs(R.mounts) do m() end
	T.eq(reads, 1)
	answer = { text = "Attracting: Farm" }
	R.handlers["industry_closure.tick"]()
	tree = B.tree(R.fn({ entityId = 50 }))
	T.eq(tree.w, "BoxLayout", "a layout root")
	local c = tree.children[1]
	T.eq(c.w, "Component"); T.eq(c.meta.class, "aom-attract-banner")
	local tv = c.layout.children[1]
	T.eq(tv.text, "Attracting: Farm"); T.eq(tv.meta.class, "font-scale-body, aom-attract-banner-text")
	-- the answer gone (built): empty again
	answer = nil
	R.handlers["industry_closure.tick"]()
	T.eq(#(B.tree(R.fn({ entityId = 50 })).children or {}), 0)
	-- a raising read: empty, no error
	api.gui.fireGuiScriptEvent = function() error("restricted") end
	R.handlers["industry_closure.tick"]()
	T.eq(B.tree(R.fn({ entityId = 50 })).w, "BoxLayout")
end)

T.test("banner css: base's notification entry's values; the colours from base's files, written out without them", function()
	local function load(gres)
		local env = setmetatable({}, { __index = _G })
		local rules = {}
		env.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) rules[sel] = props end end }
			end
			error("stylesheet requires " .. tostring(name))
		end
		local saved = api.gui
		api.gui = gres and { genericRep = { find = function(p) return p end, get = function(p) return { data = gres[p] } end } } or nil
		assert(loadfile(T.root .. "/content/features/industry_closure/town_banner.css.lua", "t", env))()
		env.data()
		api.gui = saved
		return rules
	end
	local r = load(nil)["R::Component!aom-attract-banner"]
	T.truthy(r, "the selector names the Component")
	T.eq(r.backgroundImage1.fileName, "::/gui/entity_window/design/card_surface.tga")
	T.eq(r.borderImage.fileName, "::/gui/entity_window/design/card_contour.tga")
	T.near(r.backgroundColor1[1], 0x6F / 255, 1e-9); T.near(r.backgroundColor1[3], 0xA8 / 255, 1e-9); T.eq(r.backgroundColor1[4], 0.25)
	T.eq(r.margin[3], 8)
	r = load({
		["::/game_mechanics/notifications/gui/notification_colors.gres"] = { Opportunity = { Active = { 0.1, 0.2, 0.3, 1 } } },
		["::/gui/main/default_colors.gres"] = { BaseVeryLight = { 0.4, 0.5, 0.6, 1 } },
		["::/gui/main/transparency.gres"] = { High = 0.3 },
	})["R::Component!aom-attract-banner"]
	T.eq(r.backgroundColor1[1], 0.1); T.eq(r.backgroundColor1[4], 0.3); T.eq(r.borderColor[2], 0.5)
end)

------------------------------------------------------------------------
-- the attraction tool in the build menu's perks (D-20261118-11)
------------------------------------------------------------------------

do
	local A = require "hummer_age_of_mobility::/features/industry_closure/attract_tool.lua"
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local guard = require "hummer_age_of_mobility::/core/plugin_guard.lua"
	local TOOL = "hummer_age_of_mobility::/features/industry_closure/attract_tool.script"
	local dialogM = require "hummer_age_of_mobility::/features/industry_closure/dialog.lua"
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
		-- base's window container and dialog window (dialog.lua): the
		-- windows open, by recipe
		local DW = { "DialogWindow" }
		R.windows = {}
		R.DialogWindow = DW
		w.modules["/gui/menu/dialog_react_util.tl"] = { DialogWindow = DW }
		w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function()
			return {
				addSingletonWindow = function(r, props) R.windows[#R.windows + 1] = { r = r, props = props } end,
				removeAllWindows = function(r)
					local keep = {}
					for _, x in ipairs(R.windows) do if x.r ~= r then keep[#keep + 1] = x end end
					R.windows = keep
				end,
			}
		end }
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
	T.test("tool: base modules are asked with the leading :: (cursor loaded)", function()
		local w = game()
		local ok, err = pcall(function()
			gui(w)
			local asked = {}
			for _, p in ipairs(w.required) do
				T.eq(p:sub(1, 3), "::/", "asked as " .. tostring(p))
				asked[p] = true
			end
			T.truthy(asked["::/gui/main/gui_react_util.tl"], "gui_react_util asked")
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

	T.test("definitions: one item per slot in the perks tab, the type's pictures, years and cargo (no wait); empty slots hidden", function()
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
			T.eq(lines[1], "Attracts the Farm to the edge of a town.")
			T.eq(lines[2], "Fertilizer → Grain")
			T.eq(lines[3], nil, "no wait, no cost in the item's text")
			-- a raw producer: the output only; no picture of its own: vanilla's placeholder
			local saved = RES[COAL].description
			RES[COAL].description = { name = "Coal mine" }
			world._resetNames()
			tool._reset()
			d = tool.getDefinition("r1", {}, { slot = 1 })
			RES[COAL].description = saved
			T.truthy(d.description:find("\n→ Coal$"), d.description)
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

	T.test("quote_tool: the cost, the town's and the type's names, the days; no town: choose one", function()
		local w = game()
		local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
		T.eq(q.ok, true); T.eq(q.town, "e50"); T.eq(q.typeName, "Farm"); T.eq(q.cost, 500000)
		T.eq(#q.reasons, 0); T.eq(q.seq, 0); T.eq(q.last, nil)
		q = w.gui(EV_QUOTE_TOOL, { type = "farm" })
		T.eq(q.ok, false); T.eq(q.town, nil); T.eq(q.costText, "500,000")
		T.eq(table.concat(texts(A.lines(q, "none")), "|"), "info:" .. q.t.tip_choose, "no cost: it is in the dialog")
		-- the days the dialog tells (the default calendar: 30-45)
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }).days[1], 30)
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }).days[2], 45)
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

	T.test("quote_tool: every reason at once, one a line (year, the next attraction's condition, money, one on its way)", function()
		RES[FARM].availability = { yearFrom = 1920, yearTo = 0 }
		local ok, err = pcall(function()
			local w = game({ year = 1930 })
			w.gameTime = 1000
			w.event(EV_ATTRACT, { town = 50, type = "farm" })
			settle(w, 5)
			T.eq(slice(w).last.r, "attracted")
			w.year = 1910
			w.balance = 10
			w.add(60, "TOWN", {})
			w.event(EV_ATTRACT, { town = 60, type = "farm" })
			local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
			T.eq(q.ok, false)
			T.eq(#q.reasons, 4)
			T.eq(q.reasons[1], "Farm cannot be built this year")
			T.truthy(q.reasons[2]:find("^Next attraction: "), q.reasons[2])
			T.eq(q.reasons[3], "Not enough money (499,990 short)")
			T.eq(q.reasons[4], "Attracting: Farm in e60", "a request on its way: in the words of one under way")
			T.eq(q.pending, true)
			local got = texts(A.lines(q, "hover"))
			T.eq(#got, 5)
			T.eq(got[1], "info:e50", "the town's name first")
			for i = 1, 4 do T.eq(got[i + 1], "bad:" .. q.reasons[i]) end
			-- the seq and the newest attraction, for the tool to see its outcome
			T.eq(q.seq, 1); T.eq(q.last.r, "attracted"); T.eq(q.last.e, 50); T.eq(q.last.n, 1)
		end)
		RES[FARM].availability = {}
		T.truthy(ok, tostring(err))
	end)

	-- the dialog open: its props
	local function shown(R)
		T.eq(#R.windows, 1, "one dialog")
		T.eq(R.windows[1].r, R.DialogWindow)
		return R.windows[1].props
	end

	T.test("css: the dialog's reason bands - the text's width and wrap, padded inside, 4 apart, only in the dialog", function()
		local env = setmetatable({}, { __index = _G })
		local rules, order = {}, {}
		env.require = function(name)
			if name == "::/gui/main/stylesheetutil.lua" then
				return { makeAdder = function() return function(sel, props) rules[sel] = props; order[#order + 1] = sel end end }
			end
			error("stylesheet requires " .. tostring(name))
		end
		assert(loadfile(T.root .. "/content/features/industry_closure/dialog.css.lua", "t", env))()
		env.data()
		-- inside base's dialog only, as base's rule for the text
		-- (popover_react_util.css.lua 46-50)
		local band = rules["Window!popover!dialog R::DialogWindowContent TextView!aom-attract-reason"]
		T.truthy(band, "the band's rule")
		T.eq(band.size[1], 400); T.eq(band.size[2], -1)
		T.eq(band.gravity[1], 0.5); T.eq(band.gravity[2], 0.5)
		T.eq(band.textAutoWrap, true)
		T.eq(table.concat(band.padding, ","), "3,4,3,4")
		T.eq(table.concat(band.margin, ","), "0,0,4,0")
		local last = rules["Window!popover!dialog R::DialogWindowContent TextView!aom-attract-reason!aom-attract-reason-last"]
		T.truthy(last, "the last band's rule")
		T.eq(table.concat(last.margin, ","), "0,0,0,0")
		T.eq(#order, 2, "no other rule")
		for _, sel in ipairs(order) do
			T.eq(sel:find("error-tape", 1, true), nil, "error-tape itself untouched")
		end
	end)

	T.test("tool: the hover - the town's name alone; one that cannot be attracted to, its name and every reason", function()
		local w = game()
		local tool, R, B = gui(w)
		local params = { customParam = { tag = "farm", slot = 2 } }
		local h = tool._onHover(params, 50)
		T.eq(h.mouseCursor, 17, "vanilla's prospection cursor")
		T.eq(h.param.recipe, tool._Tooltip)
		local p = h.param.param
		T.eq(p.town, 50); T.eq(p.tag, "farm")
		T.eq(table.concat(texts(p.hover), "|"), "good:e50")
		local tip = R.recipes[tool._Tooltip]
		local node = tip(p)
		local tree = B.tree(node)
		T.eq(#tree.children, 1); T.eq(tree.children[1].text, "e50"); T.eq(tree.children[1].meta.class, "font-scale-body, success")
		T.eq(#B.outside(node), 0, "no node outside the tree")
		-- off the towns, and over an industry: choose a town
		T.eq(texts(tool._onHover(params, nil).param.param.hover)[1], "info:Select Town to Attract the Industry")
		T.eq(texts(tool._onHover(params, 100).param.param.hover)[1], "info:Select Town to Attract the Industry")
		-- short of money: the name, then the reason in red
		w.balance = 10
		w.clock = w.clock + 1
		T.eq(table.concat(texts(tool._onHover(params, 50).param.param.hover), "|"), "info:e50|bad:Not enough money (499,990 short)")
	end)

	T.test("tool: a click opens the dialog - the type, the town, the days, the cost on the button; it sends from a join and leaves the tool", function()
		local w = game()
		local tool, R = gui(w)
		local aborted = 0
		local params = { customParam = { tag = "farm", slot = 2 }, abort = function() aborted = aborted + 1 end }
		tool._onSelect(params, 50)
		local d = shown(R)
		T.eq(d.windowTitle, "Industry attraction")
		T.eq(d.displayText, "Farm will be attracted to e50 and built on the edge of town in about 30–45 days. If it cannot be built, the cost is refunded.")
		T.eq(d.x, 0.5); T.eq(d.y, 0.5)
		T.eq(#d.choices, 2)
		T.eq(d.choices[1].text, "Attract for 500,000"); T.eq(d.choices[1].enabled, true); T.eq(d.choices[1].tooltip, nil)
		T.eq(d.choices[1].isSecondary, nil, "the main button")
		T.eq(d.choices[2].text, "Cancel"); T.eq(d.choices[2].isSecondary, true); T.eq(d.choices[2].onClick, nil)
		T.eq(d.onBackChoiceIndex, 2, "Esc cancels")
		T.eq(d.makeContent, nil, "no reason lines above the text when it can be pressed")
		T.eq(dialogM.shown().town, 50)
		T.eq(dialogM.shown().ok, true); T.eq(dialogM.shown().text, d.displayText); T.eq(dialogM.shown().reasons, nil)
		R.runJoins()
		T.eq(#w.kinds("event"), 0, "nothing sent by opening it")
		-- a dialog replaced by a newer one: its button sends nothing
		local old = d
		tool._onSelect(params, 50)
		d = shown(R)
		old.onClose(); old.choices[1].onClick()
		R.runJoins()
		T.eq(#w.kinds("event"), 0, "the older dialog's press")
		-- vanilla's button calls onClose, then the choice's onClick
		d.onClose()
		d.choices[1].onClick()
		T.eq(#w.kinds("event"), 0, "not in the click")
		R.runJoins()
		local ev = w.kinds("event")
		T.eq(#ev, 1); T.eq(ev[1].id, ID); T.eq(ev[1].name, EV_ATTRACT); T.eq(ev[1].p.town, 50); T.eq(ev[1].p.type, "farm")
		R.runJoins()
		T.eq(aborted, 1, "the tool left")
		T.eq(dialogM.shown(), nil)
		-- pressed twice: sent once
		d.choices[1].onClick()
		R.runJoins()
		T.eq(#w.kinds("event"), 1)
		-- the request arrives: paid, under way; the next quote says so
		w.event(ev[1].name, ev[1].p)
		w.tick()
		w.clock = w.clock + 1
		T.eq(texts(tool._onHover(params, 50).param.param.hover)[2], "bad:Attracting: Farm in e50")
	end)

	T.test("tool: Cancel and Esc close the dialog and leave the tool on; another town replaces it", function()
		local w = game()
		w.add(60, "TOWN", {})
		local tool, R = gui(w)
		local aborted = 0
		local params = { customParam = { tag = "farm", slot = 2 }, abort = function() aborted = aborted + 1 end }
		tool._onSelect(params, 50)
		tool._onSelect(params, 60)
		T.eq(shown(R).displayText:find("e60", 1, true) ~= nil, true, "the second town's")
		T.eq(dialogM.shown().town, 60)
		-- Cancel: vanilla calls onClose
		shown(R).onClose()
		R.runJoins()
		T.eq(#R.windows, 0); T.eq(dialogM.shown(), nil); T.eq(aborted, 0); T.eq(#w.kinds("event"), 0)
		-- no town, no type: no dialog
		tool._onSelect(params, nil); tool._onSelect({ customParam = {} }, 50)
		T.eq(#R.windows, 0)
	end)

	T.test("tool: a town that cannot be attracted to - the button greyed, every reason in its tooltip and above the text; pressing sends nothing", function()
		local w = game()
		local tool, R, B = gui(w)
		w.balance = 10
		local params = { customParam = { tag = "farm", slot = 2 }, abort = function() end }
		tool._onSelect(params, 50)
		local d = shown(R)
		T.eq(d.choices[1].enabled, false)
		T.eq(d.choices[1].tooltip, "Not enough money (499,990 short)")
		T.eq(d.choices[1].text, "Attract for 500,000")
		-- the text as when it can be pressed; every reason above it, red as
		-- the map tooltip's, one a line (makeContent, D-20261218-26)
		T.eq(d.displayText, "Farm will be attracted to e50 and built on the edge of town in about 30–45 days. If it cannot be built, the cost is refunded.")
		T.eq(type(d.makeContent), "function")
		local function reasonLines(props)
			local made = B.made
			local node = props.makeContent()
			local tree = B.tree(node)
			T.eq(tree.w, "BoxLayout"); T.eq(tree.orientation, "v")
			T.eq(B.made - made, 1 + #tree.children, "every node made is in the column")
			local out = {}
			for i, c in ipairs(tree.children) do
				-- the map tooltip's red, plus the dialog's own class (its
				-- width, wrap, padding and gap: dialog.css.lua); the last
				-- one keeps no gap below it (the text's own 16 stays)
				T.eq(c.meta.class, "font-scale-body, error-tape, aom-attract-reason"
					.. (i == #tree.children and ", aom-attract-reason-last" or ""))
				out[#out + 1] = c.text
			end
			return out
		end
		T.eq(table.concat(reasonLines(d), "|"), "Not enough money (499,990 short)")
		-- the text the same as the pressable dialog's, compared directly
		local greyedText = d.displayText
		w.balance = 10000000
		tool._onSelect(params, 50)
		T.eq(shown(R).choices[1].enabled, true)
		T.eq(shown(R).displayText, greyedText, "greyed or not, one text")
		w.balance = 10
		tool._onSelect(params, 50)
		d = shown(R)
		T.eq(d.choices[1].enabled, false)
		T.eq(dialogM.shown().ok, false); T.eq(table.concat(dialogM.shown().reasons, "|"), "Not enough money (499,990 short)")
		T.eq(dialogM.shown().text, d.displayText)
		T.eq(dialogM.confirm(), false, "the test event's press refused too")
		d.choices[1].onClick()
		R.runJoins()
		T.eq(#w.kinds("event"), 0)
		-- every reason, one a line
		w.add(60, "TOWN", {})
		w.balance = 10000000
		w.event(EV_ATTRACT, { town = 60, type = "farm" })
		w.tick()
		w.balance = 10
		tool._onSelect(params, 50)
		T.eq(shown(R).choices[1].tooltip, "Attracting: Farm in e60\nNot enough money (499,990 short)")
		T.eq(table.concat(reasonLines(shown(R)), "|"), "Attracting: Farm in e60|Not enough money (499,990 short)", "two reasons: two lines, in order")
		T.eq(shown(R).choices[1].enabled, false)
		-- a TextView that raises: an empty column in their place, logged
		-- (a nil would leave a hole at the head of base's children, and the
		-- text and the buttons might not show)
		rawset(B.b, "TextView", function() error("builtin TextView broken") end)
		local okE, empty = pcall(shown(R).makeContent)
		rawset(B.b, "TextView", nil)
		T.eq(okE, true)
		local et = B.tree(empty)
		T.eq(et.w, "BoxLayout"); T.eq(et.orientation, "v"); T.eq(#et.children, 0, "an empty column")
		T.truthy(w.logsWith("reason lines not made") >= 1)
		-- the whole builtin raising: not even the column, nil; the dialog stays
		B.broken = true
		local okR, node = pcall(shown(R).makeContent)
		T.eq(okR, true); T.eq(node, nil)
		T.truthy(w.logsWith("reason lines not made") >= 1)
		B.broken = nil
	end)

	T.test("tool: no window container or no dialog window - no dialog, logged once a kind, nothing sent", function()
		local w = game()
		local tool, R = gui(w)
		w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function() error("no container") end }
		local params = { customParam = { tag = "farm", slot = 2 }, abort = function() end }
		tool._onSelect(params, 50)
		R.runJoins()
		T.eq(#R.windows, 0); T.eq(dialogM.shown(), nil); T.eq(#w.kinds("event"), 0)
		T.truthy(w.logsWith("no confirmation") >= 1)
		-- a raising addSingletonWindow
		w.modules["/gui/main/game_react_globals.tl"] = { getDefaultWindowApi = function()
			return { removeAllWindows = function() end, addSingletonWindow = function() error("bad props") end }
		end }
		tool._onSelect(params, 50)
		T.eq(dialogM.shown(), nil)
		T.truthy(w.logsWith("dialog not shown") >= 1)
	end)

	T.test("menu: greyed while one is under way and while the next attraction waits, the reason with the type's own", function()
		local w = game()
		local tool, R = gui(w)
		local d = tool.getDefinition("r2", {}, { slot = 2 })
		T.eq(d.disabled, nil)
		-- the status is asked from a join, not in the menu's step
		local asked = 0
		local real = api.gui.fireGuiScriptEvent
		api.gui.fireGuiScriptEvent = function(id, name, p)
			if name == "industry_closure.attract_status" then asked = asked + 1 end
			return real(id, name, p)
		end
		T.eq(asked, 0, "not in the step")
		R.runJoins()
		T.eq(asked, 1)
		-- under way
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		w.tick()
		T.eq(d.disabled, nil, "not asked again yet")
		R.runJoins()
		T.eq(asked, 1, "within a second: kept")
		w.clock = w.clock + 1
		T.eq(d.disabled, nil)
		R.runJoins()
		T.eq(asked, 2)
		T.eq(d.disabled.message, "Attracting: Farm in e50")
		-- the same answer: the same text, not made again
		local made = tool._reasonsMade()
		w.clock = w.clock + 1
		local _ = d.disabled
		R.runJoins()
		_ = d.disabled
		T.eq(tool._reasonsMade(), made)
		-- built, the next waits: the condition instead
		settle(w, 5)
		w.clock = w.clock + 1
		local _2 = d.disabled
		R.runJoins()
		T.truthy(d.disabled.message:find("^Next attraction: "), d.disabled.message)
		-- an answer that raises: logged, the last reasons kept
		api.gui.fireGuiScriptEvent = function() error("API is currently restricted") end
		w.clock = w.clock + 1
		local _3 = d.disabled
		R.runJoins()
		T.truthy(w.logsWith("attract_status failed") >= 1)
		api.gui.fireGuiScriptEvent = real
		-- a join lost before it ran: queued again after enough steps
		R.joins = {}
		for _ = 1, 700 do local _4 = d.disabled end
		T.truthy(#R.joins >= 1)
	end)

	T.test("dialog and menu reason: pure, odd input", function()
		T.eq(A.dialog(nil), nil); T.eq(A.dialog({ town = "x" }), nil, "no labels"); T.eq(A.dialog({ t = {} }), nil, "no town")
		local t = { attract_title = "T", dlg_text = "{1}/{2}/{3}/{4}", dlg_ok = "for {1}", dlg_cancel = "C", tip_failed = "F" }
		local d = A.dialog({ t = t, town = "Bewdley", typeName = "Farm", days = { 30, 45 }, costText = "1", ok = true, reasons = {} })
		T.eq(d.title, "T"); T.eq(d.text, "Bewdley/Farm/30/45"); T.eq(d.okText, "for 1"); T.eq(d.okEnabled, true); T.eq(d.okTip, nil); T.eq(d.cancelText, "C")
		T.eq(d.reasons, nil, "pressable: no reason lines")
		local keys = {}
		for k in pairs(d) do keys[#keys + 1] = k end
		table.sort(keys)
		T.eq(table.concat(keys, ","), "cancelText,okEnabled,okText,text,title", "pressable: as before")
		d = A.dialog({ t = t, town = "Bewdley", ok = false })
		T.eq(d.okEnabled, false); T.eq(d.okTip, "F", "no reasons: a generic one"); T.eq(d.text, "Bewdley//?/?"); T.eq(d.okText, "for ?")
		T.eq(#d.reasons, 1); T.eq(d.reasons[1], "F", "no reasons: the generic one, one line")
		d = A.dialog({ t = t, town = "Bewdley", typeName = "Farm", days = { 30, 45 }, ok = false, reasons = { "r1", "r2" } })
		T.eq(table.concat(d.reasons, "|"), "r1|r2", "every reason, in order, apart from the text")
		T.eq(d.text, "Bewdley/Farm/30/45", "the text as when it can be pressed")
		T.eq(d.okTip, "r1\nr2")
		T.eq(A.menuReason(nil, nil), nil); T.eq(A.menuReason("", {}), nil)
		T.eq(A.menuReason("a", { "b", "", 3, "c" }), "a\nb\nc")
		T.eq(A.menuReason(nil, { "b" }), "b")
		T.eq(#A.lines(nil, "hover"), 0); T.eq(#A.lines({}, "hover"), 0)
		T.eq(table.concat(texts(A.lines({ t = {}, ok = false, town = "x" }, "hover")), "|"), "info:x|bad:?", "no reasons: one generic line")
		-- a cycle in the cargo does no harm
		local c = { name = "Coal" }
		c.self = c
		T.eq(A.description({ name = "X", ins = { c }, outs = { c } }, { item_desc = "{1}" }), "X\nCoal → Coal", "no labels: the lines it has")
		T.eq(A.fill("{1}-{2}-{3}", "a", nil, 3), "a--3")
	end)

	--------------------------------------------------------------------
	-- not unlocked yet (D-20261129-22): "未解禁の産業は誘致できない（資源産業含む）"
	--------------------------------------------------------------------

	-- the climates' cargoRequiredIndustries as base 40444 economy.zip has
	-- them (<climate>.eco.lua), the types only
	local CHAINS = {
		temperate = {
			beverages = { "brewery", "farm", "glass_works", "sand_excavator" },
			bricks = { "bricks_works", "clay_pit" },
			chemicals = { "oil_platform", "oil_refinery" },
			clay = { "clay_pit" },
			clothes = { "chemical_plant", "cotton_farm", "farm", "livestock_farm", "oil_platform", "oil_refinery", "textile_factory", "weaving_mill" },
			coal = { "coal_mine" },
			crude_oil = { "oil_platform" },
			dyes = { "chemical_plant", "oil_platform", "oil_refinery" },
			fabric = { "cotton_farm", "farm", "livestock_farm", "weaving_mill" },
			fish = { "fishing_grounds" },
			fuel = { "oil_platform", "oil_refinery" },
			furniture = { "forest", "furniture_factory", "glass_works", "sand_excavator", "saw_mill" },
			glass = { "glass_works", "sand_excavator" },
			logs = { "forest" },
			machines = { "chemical_plant", "coal_mine", "iron_ore_mine", "machine_factory", "oil_platform", "oil_refinery", "steel_mill" },
			meat = { "farm", "livestock_farm" },
			planks = { "forest", "saw_mill" },
			sheet_metal = { "coal_mine", "iron_ore_mine", "steel_mill" },
			steel = { "coal_mine", "iron_ore_mine", "steel_mill" },
			stone = { "quarry" },
			tinned_food = { "coal_mine", "farm", "fishing_grounds", "food_factory", "iron_ore_mine", "livestock_farm", "steel_mill" },
			tools = { "chemical_plant", "forest", "oil_platform", "oil_refinery", "saw_mill", "tool_factory" },
			vegetables = { "farm" },
			vehicles = { "chemical_plant", "coal_mine", "iron_ore_mine", "machine_factory", "oil_platform", "oil_refinery", "steel_mill", "vehicle_factory" },
		},
		-- the parts the tests look at
		tropic = {
			clothes = { "chemical_plant", "cotton_farm", "farm", "livestock_farm", "oil_platform", "oil_refinery", "textile_factory", "weaving_mill" },
			fuel = { "oil_platform", "oil_refinery" },
			logs = { "forest" },
			meat = { "farm", "livestock_farm" },
			vehicles = { "chemical_plant", "coal_mine", "iron_ore_mine", "machine_factory", "oil_platform", "oil_refinery", "rubber_farm", "steel_mill", "tire_factory", "vehicle_factory" },
			steel = { "coal_mine", "iron_ore_mine", "steel_mill" },
		},
		subarctic = {
			books = { "chemical_plant", "forest", "oil_platform", "oil_refinery", "oil_well", "paper_mill", "printing_press", "saw_mill" },
			planks = { "forest", "saw_mill" },
			meat = { "farm", "livestock_farm" },
			fuel = { "oil_platform", "oil_refinery", "oil_well" },
			clothes = { "chemical_plant", "farm", "livestock_farm", "oil_platform", "oil_refinery", "oil_well", "textile_factory", "weaving_mill" },
		},
	}
	local LOCK_TOOLS = "Needs Tools unlocked: grow the map's towns together to raise the town pyramid (\"Town growth\")"
	local LOCK_NONE = "Not unlocked yet: grow the map's towns together to raise the town pyramid (\"Town growth\")"
	local TEMPERATE_LOCKED = "brewery,chemical_plant,cotton_farm,food_factory,furniture_factory,machine_factory,textile_factory,tool_factory,vehicle_factory,weaving_mill"

	local function unlocked(...)
		local u = {}
		for _, k in ipairs({ ... }) do u[k] = true end
		return { height = 0, done = 4, unlocked = u }
	end

	T.test("unlocked: temperate's start greys the ten types of the unlock table's chains only, raw ones too", function()
		local start = A.lockedTypes(CHAINS.temperate, unlocked())
		T.eq(A.setText(start), TEMPERATE_LOCKED)
		-- a new game before industry_unlock's first look: no record, nothing unlocked
		T.eq(A.setText(A.lockedTypes(CHAINS.temperate, nil)), TEMPERATE_LOCKED)
		-- the start's cargo's chains stay open, raw industries and works alike
		for _, tag in ipairs({ "farm", "forest", "saw_mill", "steel_mill", "coal_mine", "iron_ore_mine", "oil_refinery", "glass_works", "fishing_grounds", "quarry", "clay_pit" }) do
			T.eq(start[tag], nil, tag .. " in a chain of the start's cargo")
		end
		-- a type in no chain (another mod's, the strawberry farm) is never greyed
		T.eq(start.strawberry_farm, nil)
		T.eq(A.unlockReason({ tag = "strawberry_farm" }, start, { tip_locked = "L {1}", tip_locked_none = "N" }), nil)
		T.eq(A.unlockReason({ tag = "brewery" }, { brewery = "Beverages" }, { tip_locked = "L {1}", tip_locked_none = "N" }), "L Beverages")
		T.eq(A.unlockReason({ tag = "brewery" }, { brewery = true }, { tip_locked = "L {1}", tip_locked_none = "N" }), "N", "no name: the plain reason")
		-- the cargo that opens it: brewery by beverages, the tool factory by tools
		T.eq(start.brewery, "beverages"); T.eq(start.tool_factory, "tools")
	end)

	T.test("unlocked: one cargo unlocked opens its whole chain, works and raw alike, and nothing else", function()
		-- clothes (as industry_unlock unlocks it in a temperate game): the
		-- cotton farm (raw), the weaving mill, the textile factory and the
		-- chemical plant open; the rest stay
		local s = A.lockedTypes(CHAINS.temperate, unlocked("clothes"))
		T.eq(s.cotton_farm, nil); T.eq(s.weaving_mill, nil); T.eq(s.textile_factory, nil); T.eq(s.chemical_plant, nil)
		T.truthy(s.brewery); T.truthy(s.tool_factory)
		-- tools: the chemical plant and the tool factory, not the cotton farm
		s = A.lockedTypes(CHAINS.temperate, unlocked("tools"))
		T.eq(s.chemical_plant, nil); T.eq(s.tool_factory, nil); T.truthy(s.cotton_farm); T.truthy(s.weaving_mill)
		-- the function's own rule only (dyes and fabric are never unlocked
		-- in a game, no town demands them): a cargo in the record opens its
		-- chain whatever it is
		s = A.lockedTypes(CHAINS.temperate, unlocked("dyes"))
		T.eq(s.chemical_plant, nil); T.truthy(s.cotton_farm)
		s = A.lockedTypes(CHAINS.temperate, unlocked("fabric"))
		T.eq(s.cotton_farm, nil); T.eq(s.weaving_mill, nil); T.truthy(s.chemical_plant); T.truthy(s.textile_factory)
		-- beverages: the brewery only
		s = A.lockedTypes(CHAINS.temperate, unlocked("beverages"))
		T.eq(A.setText(s), "chemical_plant,cotton_farm,food_factory,furniture_factory,machine_factory,textile_factory,tool_factory,vehicle_factory,weaving_mill")
		-- clothes: every type of its chain, the cotton farm (raw) among them
		s = A.lockedTypes(CHAINS.temperate, unlocked("clothes"))
		T.eq(A.setText(s), "brewery,food_factory,furniture_factory,machine_factory,tool_factory,vehicle_factory")
		-- all of them: none left (nil)
		T.eq(A.lockedTypes(CHAINS.temperate, unlocked("beverages", "clothes", "furniture", "machines", "tinned_food", "tools", "vehicles")), nil)
		-- industry_unlock done with every height: nothing greyed, whatever is left
		T.eq(A.lockedTypes(CHAINS.temperate, { done = 12, unlocked = {} }), nil)
		T.eq(A.lockedTypes(CHAINS.temperate, { done = 7, allDone = true, unlocked = {} }), nil)
	end)

	T.test("unlocked: tropical vehicles open the rubber farm and the tyre factory; subarctic books the paper mill and the press", function()
		local s = A.lockedTypes(CHAINS.tropic, unlocked())
		T.truthy(s.rubber_farm); T.truthy(s.tire_factory); T.truthy(s.textile_factory)
		s = A.lockedTypes(CHAINS.tropic, unlocked("vehicles"))
		T.eq(s.rubber_farm, nil); T.eq(s.tire_factory, nil); T.eq(s.vehicle_factory, nil); T.eq(s.machine_factory, nil)
		T.eq(A.setText(s), "cotton_farm,textile_factory,weaving_mill")
		s = A.lockedTypes(CHAINS.subarctic, unlocked())
		T.truthy(s.paper_mill); T.truthy(s.printing_press)
		s = A.lockedTypes(CHAINS.subarctic, unlocked("books"))
		T.eq(s.paper_mill, nil); T.eq(s.printing_press, nil); T.eq(s.chemical_plant, nil)
		T.eq(A.setText(s), "textile_factory,weaving_mill")
	end)

	T.test("unlocked: no table, an empty one or odd input greys nothing; a cycle does no harm", function()
		T.eq(A.lockedTypes(nil, unlocked()), nil)
		T.eq(A.lockedTypes({}, unlocked()), nil)
		T.eq(A.lockedTypes("x", unlocked()), nil)
		-- a row that is not a list, another mod's category (no tier: the start's)
		T.eq(A.lockedTypes({ tools = "x", modcargo = { "mod_works" } }, unlocked()), nil)
		T.eq(A.setText(A.lockedTypes({ tools = { "tool_factory" }, modcargo = { "mod_works" } }, { unlocked = "x" })), "tool_factory")
		-- a chain table holding itself as a row: no list, nothing from it
		local c = { tools = { "tool_factory" } }
		c.loop = c
		T.eq(A.setText(A.lockedTypes(c, unlocked())), "tool_factory")
		T.eq(A.unlockReason(nil, { a = true }, {}), nil); T.eq(A.unlockReason({ tag = "a" }, nil, {}), nil)
		T.eq(A.unlockReason({}, { a = true }, {}), nil)
		T.eq(A.unlockReason({ tag = "a" }, { a = true }, nil), "?", "no labels: a reason still, so the menu greys too")
		T.eq(A.ownReason({ tag = "a" }, { a = true }, nil, nil), "?")
		T.eq(A.unlockReason({ tag = "a" }, { a = "" }, { tip_locked = "L {1}", tip_locked_none = "N" }), "N")
		T.eq(A.setText(nil), ""); T.eq(A.setText({}), "")
	end)

	T.test("unlocked: the chain table read from the economy once, its types sorted; unread or empty is nil", function()
		game({ chains = { tools = { tool_factory = 0.04, forest = 0.06 }, [3] = { x = 1 } } })
		local c = world.chains()
		T.eq(table.concat(c.tools, ","), "forest,tool_factory")
		T.eq(c[3], nil, "a key that is not a category left out")
		game()
		T.eq(world.chains(), nil, "no table")
		game({ chains = {} })
		T.eq(world.chains(), nil, "an empty table")
		game({ chains = setmetatable({}, { __pairs = function() error("unreadable") end, __index = function() error("unreadable") end }) })
		T.eq(world.chains(), nil, "a table that raises")
	end)

	-- a world whose coal mine (raw, on the map) and farm (works) are both in
	-- a chain of the unlock table only: the coal mine in tools', the farm in
	-- beverages'; industry_unlock's record as rec
	local function lockedWorld(rec, opts)
		opts = opts or {}
		local w = game({ chains = opts.chains or { tools = { coal_mine = 0.1 }, beverages = { farm = 0.1 }, fuel = { oil_refinery = 0.1 } },
			categories = opts.categories })
		w.names = { "industry_closure", "industry_unlock" }
		w.state.data = w.state.data or { f = {}, v = {}, core = { on = {}, subs = {} } }
		w.state.data.f = w.state.data.f or {}
		w.state.data.v = w.state.data.v or {}
		w.state.data.f.industry_unlock = rec
		w.state.data.v.industry_unlock = T.feature("industry_unlock").gameScript.stateVersion
		return w
	end

	T.test("unlocked: both menus greyed with the reason, the type on the map too; one cargo unlocked opens its chain only", function()
		local w = lockedWorld(unlocked())
		local tool, R = gui(w)
		local list = A.slots(world.types(), world.typeInfos())
		local by = {}
		for i, e in ipairs(list) do by[e.tag] = tool.getDefinition("r" .. i, {}, { slot = i }) end
		T.eq(by.coal_mine.menuCategory.categories[1].category, "prospections", "the raw one in vanilla's Prospecting tab")
		T.eq(by.farm.menuCategory.categories[1].category, "hummer_aom_attraction")
		-- before the status is read: nothing greyed for it
		T.eq(by.coal_mine.disabled, nil)
		R.runJoins()
		-- the coal mine is on the map (entity 100): still greyed
		-- the coal mine opened by tools (named), the farm by beverages (no
		-- cargo of it in the repository: the plain words)
		T.eq(by.coal_mine.disabled.message, LOCK_TOOLS)
		T.eq(by.farm.disabled.message, LOCK_NONE)
		-- (the line once a change in the game's one GUI state; each test
		-- worker loads the feature afresh)
		T.truthy(w.logsWith("not unlocked yet: coal_mine,farm") >= 1)
		-- the map's tooltip and the dialog refuse with the same words
		local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" })
		T.eq(q.ok, false); T.eq(q.locked, true); T.eq(q.reasons[1], LOCK_TOOLS); T.eq(#q.reasons, 1)
		T.eq(table.concat(texts(A.lines(q, "hover")), "|"), "info:e50|bad:" .. LOCK_TOOLS)
		T.eq(A.dialog(q).okEnabled, false); T.eq(A.dialog(q).okTip, LOCK_TOOLS)
		T.eq(dialogM.testOpen(R, { town = 50, tag = "farm" }), true)
		T.eq(w.logsWith("test dialog shown for farm near 50: greyed: " .. LOCK_NONE), 1)
		dialogM._reset()
		-- tools unlocked (industry_unlock's next month): the coal mine opens
		-- (on the map: the demand's rule lets it), the farm stays greyed
		w.state.data.f.industry_unlock = unlocked("tools")
		w.clock = w.clock + 1
		local _ = by.coal_mine.disabled
		R.runJoins()
		T.eq(by.coal_mine.disabled, nil)
		T.eq(by.farm.disabled.message, LOCK_NONE)
		T.truthy(w.logsWith("not unlocked yet: farm") >= 1)
		q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" })
		T.eq(q.ok, true); T.eq(q.locked, nil)
		-- beverages too: the farm's own rules again (the mock's towns have
		-- no readable needs: the demand greys nothing)
		w.state.data.f.industry_unlock = unlocked("tools", "beverages")
		w.clock = w.clock + 1
		_ = by.farm.disabled
		R.runJoins()
		T.eq(by.farm.disabled, nil)
		T.truthy(w.logsWith("not unlocked yet: none") >= 1)
	end)

	T.test("unlocked: industry_unlock off, a type in no chain, an unread table - as before", function()
		-- off: nothing greyed for it, the record is not read
		local w = lockedWorld(unlocked())
		w.modParams = { industry_unlock = 1 }
		local tool, R = gui(w)
		local d = tool.getDefinition("r1", {}, { slot = 1 })
		R.runJoins()
		T.eq(d.disabled, nil, "the coal mine on the map: open")
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" }).ok, true)
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" }).ok, true)
		T.eq(w.logsWith("not unlocked yet"), 0)
		-- on, the types in no chain: open (the coal mine on the map)
		w = lockedWorld(unlocked(), { chains = { tools = { tool_factory = 0.1 } } })
		tool, R = gui(w)
		d = tool.getDefinition("r1", {}, { slot = 1 })
		R.runJoins()
		T.eq(d.disabled, nil)
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" }).ok, true)
		-- the table unread (nil) or empty: nothing greyed, said in the log
		for _, chains in ipairs({ false, {} }) do
			w = lockedWorld(unlocked(), { chains = chains })
			if chains == false then api.res.economyRep.get = function() return { placementParams = { coal_mine = {}, farm = {} } } end end
			tool, R = gui(w)
			d = tool.getDefinition("r1", {}, { slot = 1 })
			R.runJoins()
			T.eq(d.disabled, nil)
			T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" }).ok, true)
			T.truthy(w.logsWith("not unlocked yet: none (no chain table read)") >= 1)
		end
	end)

	T.test("unlocked: the reason's words in one place, ja and en", function()
		-- D-20261129-23: the words as decided, letter for letter
		T.eq(f.strings.tip_locked.ja, "{1}が解禁されると誘致できます。地図の町をそろえて育てると、町のピラミッドが高くなり、解禁されます（「町の成長」）")
		T.eq(f.strings.tip_locked.en, "Needs {1} unlocked: grow the map's towns together to raise the town pyramid (\"Town growth\")")
		T.eq(f.strings.tip_locked_none.ja, "この産業は、まだ解禁されていません。地図の町をそろえて育てると、町のピラミッドが高くなり、解禁されます（「町の成長」）")
		T.eq(f.strings.tip_locked_none.en, "Not unlocked yet: grow the map's towns together to raise the town pyramid (\"Town growth\")")
		-- no full stop at the end, as tip_demand
		for _, k in ipairs({ "tip_locked", "tip_locked_none" }) do
			T.truthy(not f.strings[k].ja:find("。$") and not f.strings[k].en:find("%.$"), k)
		end
		-- the status answer carries the set; the GUI event is subscribed
		local subscribed = false
		for _, e in ipairs(f.gameScript.events) do if e == "industry_closure.attract_status" then subscribed = true end end
		T.truthy(subscribed)
		local w = lockedWorld(unlocked())
		local r = w.gui("industry_closure.attract_status", {})
		T.eq(A.setText(r.locked), "coal_mine,farm")
		T.eq(r.locked.coal_mine, "Tools"); T.eq(r.locked.farm, true)
		-- the same table while the record's unlocks stay the same (one GUI
		-- worker, as the game's one GUI state)
		local worker = T.worker(w.names, w)
		local function ask() return worker.guiHandleEvent(nil, w.state, w.guiState, "", ID, "industry_closure.attract_status", {}).locked end
		local first = ask()
		T.truthy(first ~= nil); T.truthy(ask() == first, "the same table")
		w.state.data.f.industry_unlock = unlocked("tools")
		local after = ask()
		T.truthy(after ~= first); T.eq(A.setText(after), "farm")
		T.truthy(ask() == after)
	end)

	T.test("unlocked: named only when one cargo towns demand opens it first; two in that tier or none, true", function()
		-- temperate as the economy has it: dyes and fabric have no land use
		local towns = function(cat) return cat ~= "dyes" and cat ~= "fabric" end
		local s = A.lockedTypes(CHAINS.temperate, unlocked(), towns)
		-- the cotton farm, the weaving mill and the textile factory: clothes alone
		T.eq(s.cotton_farm, "clothes"); T.eq(s.weaving_mill, "clothes"); T.eq(s.textile_factory, "clothes")
		-- the chemical plant: clothes, machines and tools in tier 3 (which
		-- comes first depends on the towns' slots): no name
		T.eq(s.chemical_plant, true)
		-- the vehicle factory: vehicles alone; the machine factory: machines
		-- (tier 3) before vehicles (tier 4)
		T.eq(s.vehicle_factory, "vehicles"); T.eq(s.machine_factory, "machines")
		T.eq(s.brewery, "beverages"); T.eq(s.tool_factory, "tools")
		-- clothes and machines unlocked: tools alone left for the chemical
		-- plant's chain (it is open already: one is enough)
		T.eq(A.lockedTypes(CHAINS.temperate, unlocked("clothes", "machines"), towns).chemical_plant, nil)
		-- a type whose only target is no town's: nothing to name
		s = A.lockedTypes({ dyes = { "chemical_plant" } }, unlocked(), towns)
		T.eq(s.chemical_plant, true)
		-- demandable unknown (nil): counted (dyes and clothes both tier 2 / 3:
		-- dyes alone in tier 2)
		T.eq(A.lockedTypes({ dyes = { "chemical_plant" } }, unlocked(), function() return nil end).chemical_plant, "dyes")
		T.eq(A.lockedTypes({ beverages = { "x" }, furniture = { "x" } }, unlocked()).x, true, "two of tier 2: no name")
	end)

	T.test("unlocked: the unlock's line alone while locked, the demand's once unlocked, in the menu and the tooltip", function()
		local t = { tip_locked = "L {1}", tip_locked_none = "N", tip_demand = "D {1}", list_sep = ", " }
		local farm = { tag = "farm", outs = { { name = "Grain", id = 14 } } }
		local none = { demanded = {}, used = {}, present = {} }
		T.eq(A.ownReason(farm, { farm = "Beverages" }, none, t), "L Beverages")
		T.eq(A.ownReason(farm, { farm = true }, none, t), "N")
		T.eq(A.ownReason(farm, nil, none, t), "D Grain")
		T.eq(A.ownReason(farm, { farm = "Beverages" }, nil, t), "L Beverages")
		T.eq(A.ownReason(farm, nil, nil, t), nil)
		-- the tool's quote: a town whose needs are read, none for grain
		local w = lockedWorld(unlocked())
		w.add(50, "TOWN", { cargoNeeds = { {}, {}, {} } })
		local q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
		T.eq(q.reasons[1], LOCK_NONE); T.eq(#q.reasons, 1, "not the demand's after it")
		local tool, R = gui(w)
		local d = tool.getDefinition("r2", {}, { slot = 2 })
		local _ = d.disabled
		R.runJoins()
		T.eq(d.disabled.message, LOCK_NONE)
		-- beverages unlocked: still greyed, by the demand's rule (no town wants grain)
		w.state.data.f.industry_unlock = unlocked("beverages")
		w.clock = w.clock + 1
		_ = d.disabled
		R.runJoins()
		T.eq(d.disabled.message, "No town or industry wants Grain yet")
		q = w.gui(EV_QUOTE_TOOL, { town = 50, type = "farm" })
		T.eq(q.reasons[1], "No town or industry wants Grain yet"); T.eq(q.locked, nil)
		-- a land use read from the economy: the name only for a cargo towns demand
		w = lockedWorld(unlocked(), { categories = { tools = { landUses = {} } } })
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" }).reasons[1], LOCK_NONE, "tools no town's demand: no name")
		w = lockedWorld(unlocked(), { categories = { tools = { landUses = { "INDUSTRIAL" } } } })
		T.eq(w.gui(EV_QUOTE_TOOL, { town = 50, type = "coal_mine" }).reasons[1], LOCK_TOOLS)
	end)

	T.test("unlocked: a record once read and unreadable for a while keeps the set, no log line; never read, nothing unlocked", function()
		local w = lockedWorld(unlocked("tools"))
		local worker = T.worker(w.names, w)
		local function ask() return worker.guiHandleEvent(nil, w.state, w.guiState, "", ID, "industry_closure.attract_status", {}).locked end
		local first = ask()
		T.eq(A.setText(first), "farm")
		local lines = w.logsWith("not unlocked yet")
		-- the record unreadable (peek nil: no slice, or another version)
		w.state.data.v.industry_unlock = 99
		T.truthy(ask() == first, "the last set kept")
		T.eq(w.logsWith("not unlocked yet"), lines, "no line")
		w.state.data.v.industry_unlock = T.feature("industry_unlock").gameScript.stateVersion
		T.truthy(ask() == first)
		-- never read: nothing unlocked (a new game before the first look)
		local w2 = lockedWorld(nil)
		local r = w2.gui("industry_closure.attract_status", {})
		T.eq(A.setText(r.locked), "coal_mine,farm")
		-- the ten of temperate with the climate's table
		w2 = lockedWorld(nil, { chains = (function()
			local c = {}
			for k, tags in pairs(CHAINS.temperate) do
				c[k] = {}
				for _, tag in ipairs(tags) do c[k][tag] = 0.1 end
			end
			return c
		end)() })
		T.eq(A.setText(w2.gui("industry_closure.attract_status", {}).locked), TEMPERATE_LOCKED)
	end)

	T.test("unlocked: the economy's cargo categories unread are not kept, asked again", function()
		game()
		local c, whole = world.cargoCategories()
		T.eq(whole, false, "no categories in the economy")
		T.eq(c.tools.demandable, nil); T.eq(c.tools.name, "Tools")
		local real = api.res.economyRep.get
		local ok, err = pcall(function()
			api.res.economyRep.get = function() return { placementParams = {}, cargoCategories = { tools = { landUses = { "INDUSTRIAL" } } } } end
			c, whole = world.cargoCategories()
			T.eq(whole, true); T.eq(c.tools.demandable, true); T.eq(c.grain.demandable, false)
			api.res.economyRep.get = function() error("gone") end
			c, whole = world.cargoCategories()
			T.eq(whole, true, "kept once whole"); T.eq(c.tools.demandable, true)
		end)
		api.res.economyRep.get = real
		T.truthy(ok, tostring(err))
	end)

	T.test("unlocked: the set is made again once the cargo categories can be read (the names follow)", function()
		-- unread first: tools' land use unknown, counted, so the coal mine is named
		local w = lockedWorld(unlocked())
		local worker = T.worker(w.names, w)
		local function ask() return worker.guiHandleEvent(nil, w.state, w.guiState, "", ID, "industry_closure.attract_status", {}).locked end
		T.eq(ask().coal_mine, "Tools")
		local real = api.res.economyRep.get
		local ok, err = pcall(function()
			-- now read: tools is no town's demand there, so no name any more
			api.res.economyRep.get = function()
				return { placementParams = { coal_mine = {}, farm = {} }, cargoRequiredIndustries = { tools = { coal_mine = 0.1 }, beverages = { farm = 0.1 } },
					cargoCategories = { tools = { landUses = {} } } }
			end
			T.eq(ask().coal_mine, true)
		end)
		api.res.economyRep.get = real
		T.truthy(ok, tostring(err))
	end)

	T.test("e2e events: the dialog opened for a town and its button pressed as a click and a press would; off, refused", function()
		local w = game()
		local _, R = gui(w)
		local ok = dialogM.testOpen(R, { town = 50, tag = "farm" })
		T.eq(ok, true)
		T.eq(shown(R).windowTitle, "Industry attraction")
		T.eq(w.logsWith("test dialog shown for farm near 50: can attract"), 1)
		T.eq(dialogM.testConfirm(), true)
		R.runJoins()
		local ev = w.kinds("event")
		T.eq(#ev, 1); T.eq(ev[1].name, EV_ATTRACT); T.eq(ev[1].p.town, 50)
		T.eq(#R.windows, 0, "closed")
		T.eq(dialogM.testConfirm(), false, "nothing open")
		T.eq(w.logsWith("test confirm refused"), 1)
		-- greyed: shown, the press refused
		w.balance = 10
		T.eq(dialogM.testOpen(R, { town = 50, tag = "farm" }), true)
		T.eq(w.logsWith("greyed: Not enough money"), 1)
		T.eq(dialogM.testConfirm(), false)
		R.runJoins()
		T.eq(#w.kinds("event"), 1)
		-- odd params: no dialog
		T.eq(dialogM.testOpen(R, nil), false); T.eq(dialogM.testOpen(R, { town = 50 }), false)
		-- the AoM button hears them only with the tools on; the skip goes on to the game script
		local sw = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
		local relayed = false
		for _, n in ipairs(sw.RELAYED) do if n == "industry_closure.attract_skip" then relayed = true end end
		T.truthy(relayed)
		local src = read(T.root .. "/content/features/aom_window/window.script.lua")
		T.truthy(src:find("react.onEvent(attractDialog.EV_TEST_OPEN, function(_, p)\n\t\tif not devTests.guiOn() then", 1, true))
		T.truthy(src:find("react.onEvent(attractDialog.EV_TEST_CONFIRM, function()\n\t\tif not devTests.guiOn() then", 1, true))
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

	T.test("notice: built - the town and the type; the camera to the new industry; the prospection sound", function()
		local w = game()
		w.gameTime = 1000
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		settle(w, 5)
		local ev = {}
		for _, c in ipairs(w.kinds("event")) do if c.id == "Notifications" then ev[#ev + 1] = c end end
		T.eq(#ev, 1)
		T.eq(ev[1].name, "add"); T.eq(ev[1].p.type, NOTICE); T.eq(ev[1].p.autoDismissDuration, 60000)
		local p = ev[1].p.params
		T.eq(p.kind, "built"); T.eq(p.param, "built"); T.eq(p.town, "e50"); T.eq(p.tag, "farm")
		T.eq(p.cost, 500000); T.eq(p.industry, 1000)
		local build = T.mock.useFn(NOTICE .. "@build")
		local focused, selected = nil, nil
		api.gui = {
			camera = { focusEntity = function(e) focused = e end },
			fireReactEvent = function(name, x) selected = { name, x.entity } end,
			genericRep = { find = function() return 1 end, get = function() return { data = { Prospection = { "p.wav" } } } end },
		}
		local d = build(p, "en")
		T.eq(d.description, "The Farm attracted to e50 has been built.")
		T.eq(d.title, "Industry attraction")
		T.eq(d.icon, "::/game_mechanics/notifications/gui/icons/building_industry_checkmark.tga")
		T.eq(d.previewImage, "ui/construction/industry/farm@2x.tga")
		T.eq(d.soundOnMount[1], "p.wav")
		T.eq(d.wouldClick(), true); T.eq(focused, nil, "would: no move")
		T.eq(d.onClick(false), true); T.eq(focused, 1000); T.eq(selected[1], "selectEntity"); T.eq(selected[2], 1000)
		-- the industry gone: no click
		w.entities[1000] = nil
		T.eq(d.wouldClick(), false)
		-- ja: no space before the product's name
		T.eq(build(p, "ja").description, "誘致したFarmが e50 に建ちました。")
		-- no sounds readable: none, no error
		api.gui = nil
		T.eq(build(p, "en").soundOnMount, nil)
	end)

	T.test("notice: failed - the reason the most draws fell in, the refund and that the next can go at once", function()
		local build = T.mock.useFn(NOTICE .. "@build")
		local p = { kind = "failed", town = "Bewdley", tag = "farm", cost = 500000, reason = "refused" }
		local d = build(p, "en")
		T.eq(d.title, "Attraction failed")
		T.eq(d.description, "Farm in Bewdley\nTracks, roads or buildings were in the way. Clear some space around the town, or try another town.\nThe cost of 500,000 has been refunded.\nYou can attract an industry again right away.")
		T.eq(d.icon, "::/game_mechanics/notifications/gui/icons/building_industry_x.tga")
		T.eq(d.onClick, nil)
		p.reason = "none"
		T.truthy(build(p, "en").description:find("^There was no land around Bewdley where the Farm could be built%. Try another town%."))
		p.reason = "near"
		T.truthy(build(p, "en").description:find("^Farm in Bewdley\nNo free land far enough from the town's buildings was found%."))
		-- ja
		p.reason = "none"
		d = build(p, "ja")
		T.eq(d.title, "誘致できませんでした")
		T.truthy(d.description:find("^Bewdley の周りに、Farmを建てられる土地がありませんでした。", 1, false))
		T.truthy(d.description:find("費用 500,000 を返しました。\n次の誘致は、すぐに申し込めます。", 1, true))
		-- an unknown reason: the first
		p.reason = "odd"
		T.truthy(build(p, "en").description:find("^There was no land", 1, false))
		-- poor: what is short
		d = build({ kind = "poor", town = "e50", tag = "farm", cost = 500000, short = 12 }, "en")
		T.eq(d.description, "Not enough money (12 short)")
		-- odd params: nothing, no error
		T.eq(build(nil, "en"), nil); T.eq(build({ kind = "odd" }, "en"), nil)
		T.eq(T.mock.useFn(NOTICE .. "@useDataState")({ kind = "failed" }) ~= nil, true)
		-- closures send no notice
		local w = game()
		w.event(EV_CLOSE, { industry = 100 })
		w.tick(); w.tick()
		for _, c in ipairs(w.kinds("event")) do T.truthy(c.id ~= "Notifications") end
	end)

	T.test("notice: failed - the title fixed, the town and the type once in the body, for every reason", function()
		local build = T.mock.useFn(NOTICE .. "@build")
		local function count(s, what)
			local n, at = 0, 1
			while true do
				local a, b = s:find(what, at, true)
				if not a then return n end
				n, at = n + 1, b + 1
			end
		end
		local WORDS = {
			en = { title = "Attraction failed", what = "Farm in %s", back = "The cost of 500,000 has been refunded.", again = "You can attract an industry again right away.",
				none = "There was no land around %s where the Farm could be built. Try another town.",
				near = "No free land far enough from the town's buildings was found. Try another town.",
				refused = "Tracks, roads or buildings were in the way. Clear some space around the town, or try another town." },
			ja = { title = "誘致できませんでした", what = "%s のFarm", back = "費用 500,000 を返しました。", again = "次の誘致は、すぐに申し込めます。",
				none = "%s の周りに、Farmを建てられる土地がありませんでした。別の町で誘致してください。",
				near = "町の建物から十分に離れた空き地が見つかりませんでした。別の町で誘致してください。",
				refused = "線路・道路・建物に重なり、建てられませんでした。町の周りを空けるか、別の町で誘致してください。" },
		}
		for lang, w in pairs(WORDS) do
			-- "odd" and no reason at all: as none. town false: no name, "?"
			for _, reason in ipairs({ "none", "near", "refused", "odd", false }) do
				for _, town in ipairs({ "Bewdley", false }) do
					local at = lang .. " " .. tostring(reason) .. " " .. tostring(town)
					local d = build({ kind = "failed", town = town or nil, tag = "farm", cost = 500000, reason = reason or nil }, lang)
					local name = town or "?"
					T.eq(d.title, w.title, at)
					local lines
					if reason == "near" or reason == "refused" then
						lines = { w.what:format(name), w[reason], w.back, w.again }
					else
						-- (the reason names both itself)
						lines = { w.none:format(name), w.back, w.again }
					end
					T.eq(d.description, table.concat(lines, "\n"), at)
					T.eq(count(d.description, name), 1, at .. ": the town once")
					T.eq(count(d.description, "Farm"), 1, at .. ": the type once")
				end
			end
		end
	end)

	T.test("notice: sounds - failed and poor vanilla's notification Initialize (gone by default in 40459), built still Prospection", function()
		local build = T.mock.useFn(NOTICE .. "@build")
		local old = api.gui
		local SFX = {
			["::/game_mechanics/notifications/gui/sound/notification_sfx.gres"] = { 1, { Initialize = { "i.wav" }, Resolve = { "r.wav" } } },
			["::/game_mechanics/towns/sound/town_sfx.gres"] = { 2, { Prospection = { "p.wav" } } },
		}
		api.gui = {
			camera = { focusEntity = function() end },
			fireReactEvent = function() end,
			genericRep = {
				find = function(path) return SFX[path] and SFX[path][1] or -1 end,
				get = function(id)
					for _, v in pairs(SFX) do if v[1] == id then return { data = v[2] } end end
					error("bad id")
				end,
			},
		}
		local ok, err = pcall(function()
			for _, lang in ipairs({ "en", "ja" }) do
				local f = build({ kind = "failed", town = "e50", tag = "farm", cost = 500000, reason = "none" }, lang)
				T.eq(#f.soundOnMount, 1); T.eq(f.soundOnMount[1], "i.wav", "failed")
				local p = build({ kind = "poor", town = "e50", tag = "farm", cost = 500000, short = 12 }, lang)
				T.eq(#p.soundOnMount, 1); T.eq(p.soundOnMount[1], "i.wav", "poor")
				local b = build({ kind = "built", town = "e50", tag = "farm", cost = 500000, industry = 1000 }, lang)
				T.eq(#b.soundOnMount, 1); T.eq(b.soundOnMount[1], "p.wav", "built: Prospection")
			end
		end)
		-- no sounds readable: shown, no soundOnMount, no error
		api.gui = nil
		local ok2, err2 = pcall(function()
			T.eq(build({ kind = "failed", town = "e50", tag = "farm", cost = 1, reason = "none" }, "en").soundOnMount, nil)
			T.eq(build({ kind = "poor", town = "e50", tag = "farm", cost = 1 }, "en").soundOnMount, nil)
		end)
		api.gui = old
		if not ok then error(err, 0) end
		if not ok2 then error(err2, 0) end
	end)

	T.test("notice: a failed send is logged and the result kept, the bill not doubled", function()
		local w = game()
		local real = api.cmd.makeScriptingSendEventCmd
		api.cmd.makeScriptingSendEventCmd = function(src, id, name, p)
			if id == "Notifications" then error("no notifications") end
			return real(src, id, name, p)
		end
		w.event(EV_ATTRACT, { town = 50, type = "farm" })
		settle(w, 5)
		api.cmd.makeScriptingSendEventCmd = real
		T.eq(slice(w).last.r, "attracted")
		T.eq(#w.kinds("journal"), 1)
		T.eq(w.logsWith("attract notice built near e50 not sent"), 1)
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
			local d = A.definition("r", 1, { tag = "x", outs = {} }, {}, {}, "TOWN", function() error("boom") end)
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
			T.eq(got[1], "info:e50"); T.eq(got[2], "bad:No town or industry wants Grain yet"); T.eq(#got, 2)
			-- a click: the dialog's button greyed with it, nothing sent
			local params = { customParam = { tag = "farm", slot = slotOf("farm") }, abort = function() end }
			tool._onSelect(params, 50)
			T.eq(R.windows[1].props.choices[1].enabled, false)
			T.eq(R.windows[1].props.choices[1].tooltip, "No town or industry wants Grain yet")
			R.windows[1].props.choices[1].onClick()
			R.runJoins()
			T.eq(#w.kinds("event"), 0, "nothing sent")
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
			T.eq(q.reasons[2], "No town or industry wants Fertilizer yet"); T.eq(q.reasons[3], "Not enough money (499,990 short)")
			-- the game script does not check it (as the year): a request queued in
			-- an older save, or sent before the month turned, still runs
			w.balance = 10000000
			w.event(EV_ATTRACT, { town = 50, type = "farm" })
			settle(w, 5)
			T.eq(slice(w).last.r, "attracted")
		end)
	end)

	T.test("strings: the tool's words are the spec's (tab, item, tooltip, notices)", function()
		local s = f.strings
		T.eq(s.attract_title.ja, "産業の誘致"); T.eq(s.attract_title.en, "Industry attraction")
		T.eq(s.item_name.ja, "産業を誘致： {1}")
		T.eq(s.tip_choose.ja, "産業を誘致する町を選択")
		T.eq(s.item_desc.ja, "町の外れに{1}を誘致します。")
		-- the texts' words (texts 1-4, provisional)
		T.eq(s.banner.ja, "誘致中: {1}"); T.eq(s.dlg_ok.ja, "{1} で誘致"); T.eq(s.dlg_cancel.ja, "やめる")
		T.eq(s.tip_busy.ja, "誘致中: {1} の{2}")
		-- the two clicks', the old notices', the cooldown's and "nothing billed" words are gone
		for _, k in ipairs({ "tip_here", "tip_here_note", "tip_armed", "tip_armed_note", "tip_cost", "tip_poor", "tip_pending", "attract_noplace",
			"notice_attracted", "notice_next", "notice_noplace", "notice_poor", "notice_failed", "res_attracted", "res_noplace", "res_cooldown",
			"cooldown", "dur_year", "dur_years", "dur_month", "dur_months", "dur_day", "dur_days", "dur_less" }) do T.eq(s[k], nil, k) end
		for k, v in pairs(s) do
			if k ~= "res_failed" and k ~= "res_upgrading" and k ~= "close_sent" then
				T.eq(v.ja:find("請求", 1, true), nil, k .. ": no \"nothing billed\" left for an attraction")
			end
		end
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

T.test("industry window: AoM's cards after the vanilla stocks (30) and before the chart (40), upgrades above closure (user, 2026-11-29)", function()
	local up = T.mock.useFn("hummer_age_of_mobility::/features/industry_upgrades/card.res@data")
	local cl = T.mock.useFn("hummer_age_of_mobility::/features/industry_closure/industry.res@data")
	T.eq(up.order, 34)
	T.eq(cl.order, 36)
	T.truthy(up.order > 30 and cl.order < 40 and up.order < cl.order)
end)

T.test("regression (2026-12-18, D-20261117-45): closure - the greyed cost button keeps its reasons' tooltip and a press arms nothing; with no reason to give it stays disabled, no tooltip", function()
	local w = game()
	w.balance = 10
	local q = quote(w, EV_QUOTE_CLOSE, { industry = 100 })
	local armed = 0
	local cb = { onArm = function() armed = armed + 1 end, onConfirm = function() armed = armed + 100 end }
	for _, step in ipairs({ "idle", "confirm" }) do
		local got = flat(panel.closure(builtin(), q, { step = step }, cb))
		local x = got.buttons[1]
		T.eq(x.meta.enabled, true, step)
		T.eq(x.meta.tooltip, "Not enough money (" .. q.shortText .. " short)", step)
		T.truthy(hasClass(x, "disabled"), step); T.truthy(hasClass(x, "primary"), step); T.truthy(hasClass(x, "aom-pay-button"), step)
		T.eq(x.content.meta.enabled, false, step)
		x.onClick()
	end
	T.eq(armed, 0, "a greyed button arms nothing (enabled now: focus or Enter could press it)")
	-- the money short with no words for it: no reason to give, greyed as
	-- before (disabled, no tooltip, not the class disabled)
	q.t.poor = ""
	local x = flat(panel.closure(builtin(), q, { step = "idle" }, cb)).buttons[1]
	T.eq(x.meta.enabled, false)
	T.eq(x.meta.tooltip, nil)
	T.eq(hasClass(x, "disabled"), false)
	x.onClick()
	T.eq(armed, 0)
	-- with the money: pressable, no tooltip, as before
	w.balance = 1e9
	q = quote(w, EV_QUOTE_CLOSE, { industry = 100 })
	x = flat(panel.closure(builtin(), q, { step = "idle" }, cb)).buttons[1]
	T.eq(x.meta.enabled, true); T.eq(x.meta.tooltip, nil); T.eq(hasClass(x, "disabled"), false)
	T.eq(x.content.meta.enabled, nil)
	x.onClick()
	T.eq(armed, 1, "pressable: arms")
	x = flat(panel.closure(builtin(), q, { step = "confirm" }, cb)).buttons[1]
	x.onClick()
	T.eq(armed, 101, "confirm")
end)
