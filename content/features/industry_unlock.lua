-- New industries come with the town pyramid (D-20261129-02 and its
-- design, 4th edition): the
-- towns ranked by level build a pyramid (industry_unlock/rules.lua), and
-- each height it rises unlocks one cargo, the least processed first and
-- vehicles last, so that a new industry is earned by growing the towns: in
-- vanilla a new cargo pops up whenever a town reaches a demand stage, so
-- new industries come too fast and as fast as the number of towns allows.
--
-- How (design 4.1):
-- - loadEconomy: vanilla's townLevels2CargoInfos keeps only its Lv0 stage,
--   so vanilla adds no demand past the cargo a town starts with (vanilla
--   only adds, never takes off, town_growth.script.tl). The stages past it
--   (base's and late_level_demands', which runs before this in the index)
--   are AoM's slot table now (rules.stages, worked out again at run time
--   from the same settings).
-- - Once a game month, while the game runs (a demand given while the game
--   stands still makes no industry: vanilla looks at the change of the
--   demand set from its last update, measured in game): the height,
--   the unlock, and every town's needs as one command per town and month
--   (makeTownUpdateCargoNeedsCmd replaces a town's whole needs, so two in
--   one month would lose the first). Strawberries hand their demand to
--   this command while this feature is on (industry_unlock/outbox.lua).
--   Vanilla then spawns the chain's industries for a cargo new on the map
--   (measured: 3 towns at once give no more than 1).
-- - Vanilla's NewCargoTypeDemand event goes with every cargo added, as
--   vanilla sends it (achievements count it).
-- Off: nothing is changed; vanilla's stages are back at the next load.
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local rules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
local outbox = require "hummer_age_of_mobility::/features/industry_unlock/outbox.lua"
local plan = require "hummer_age_of_mobility::/features/late_level_demands/plan.lua"
local defs = require "hummer_age_of_mobility::/features/strawberries/defs.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "industry_unlock"
F.name = { ja = "町のピラミッドで産業を解禁", en = "Industries unlocked by the town pyramid" }
F.description = {
	ja = "町をレベルの高い順に並べた「町のピラミッド」が高くなると、加工の回数の少ない貨物から 1 つずつ解禁され、その産業が地図に現れます。車両は最後です。Lv5 から上の需要には、解禁された貨物だけが入ります。次の高さに要るレベルは、AoM ウィンドウの「町の成長」のタブに出ます。オフならバニラと同じです。",
	en = "As the town pyramid (the towns ranked by level) rises, new cargo is unlocked one at a time, the least processed first and vehicles last, and its industries appear on the map. Demands from level 5 up take unlocked cargo only. The levels needed for the next height are shown in the AoM window's \"Town growth\" tab. Off: as in vanilla.",
}
F.defaultEnabled = true

F.strings = {
	notice_label = { ja = "新しい産業", en = "New industry" },
	notice_title = { ja = "新しい産業", en = "New industry" },
	notice_town = { ja = "{1} が Lv{2} になり、{3} が解禁されました。まもなく、その産業が地図に現れます。", en = "{1} has reached level {2}, which unlocks a new cargo: {3}. Industries that make it will appear on the map soon." },
	notice_plain = { ja = "{1} が解禁されました。まもなく、その産業が地図に現れます。", en = "A new cargo is unlocked: {1}. Industries that make it will appear on the map soon." },
	notice_last = { ja = "これで、すべての貨物が解禁されました。", en = "Every cargo is now unlocked." },
}

-- the test events (dev_tests on, sent as game script events): the state
-- in one log line; the pyramid one step higher (an unlock month without
-- growing the towns); a town's level raised through base's own experience
-- event (to watch what vanilla's level-up does with its trimmed stages)
local EV_REPORT = "industry_unlock.report_test"
local EV_RAISE = "industry_unlock.raise_test"
local EV_LEVEL = "industry_unlock.level_test"
-- the highest level level_test asks for
local LEVEL_TEST_MAX = 30

local NOTICE_TYPE = "hummer_age_of_mobility::/features/industry_unlock/notice.script"
-- game ms a notice stays in the popup area (base's default)
local NOTICE_SHOW_MS = 60000
-- unlocks kept for the telemetry recorder (it reads once a game month)
local RECENT_MAX = 16
-- log lines over ~1000 characters get cut in game
local LOG_CHUNK = 950

local TOWN_CARGO_UTIL = "::/game_mechanics/towns/town_cargo_util.tl"
local TOWN_GROWTH_CONFIG = "::/game_mechanics/towns/town_growth_config.res"
-- base town_cargo_util.townExpScaling, where the module does not say
local EXP_SCALING = 1.5

local function CT(name) return api.type.ComponentType[name] end

local function try(fn)
	local ok, v = pcall(fn)
	if ok then return v end
	return nil
end

------------------------------------------------------------------------
-- load time
------------------------------------------------------------------------

F.modifiers = {
	-- no api calls in here: data carries everything needed. After
	-- late_level_demands (index order), so its stages go too.
	loadEconomy = function(fileName, data, ctx)
		local moved = rules.trim(data)
		if moved == nil then
			ctx.log.warn("no townLevels2CargoInfos, left as it is: " .. tostring(fileName))
			return data
		end
		-- once per economy file per load: the stages now AoM's (compare with
		-- the game script's "slots" line)
		ctx.log.info(tostring(fileName) .. ": vanilla keeps Lv0, AoM's slots " .. moved)
		return data
	end,
}

------------------------------------------------------------------------
-- engine reads (game script)
------------------------------------------------------------------------

local function base(path)
	if type(ug_require) ~= "function" then return nil end
	local ok, m = pcall(ug_require, path)
	return ok and type(m) == "table" and m or nil
end

local function levelOf(tcu, town)
	if not tcu then return nil end
	local ok, level = pcall(function()
		return (tcu.getLevelAndFraction(tcu.getTownCargoState(town).experience))
	end)
	return ok and tonumber(level) and math.floor(tonumber(level)) or nil
end

-- a town's cargo needs as ids per district ({{id...}, ...}), nil when
-- unreadable (as strawberries' needsOf)
local function needsOf(town)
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
	for k = 1, 3 do out[k] = out[k] or {} end
	return out
end

-- every town { id, name, level, needs } whose level and needs could be read
local function readTowns()
	local tcu = base(TOWN_CARGO_UTIL)
	local out = {}
	local ids = engine.entitiesWith(CT("TOWN"))
	table.sort(ids)
	for _, t in ipairs(ids) do
		local level = levelOf(tcu, t)
		local needs = needsOf(t)
		if level and needs then out[#out + 1] = { id = t, name = engine.nameOf(t), level = level, needs = needs } end
	end
	return out
end

-- the land uses' numbers as the engine has them (LandUseType), names as a
-- mod may write them
local function landUse(v)
	if type(v) == "string" then
		v = v:upper()
		return rules.SLOT[v] and v or nil
	end
	local n = tonumber(v)
	if n == nil then return nil end
	local enum = try(function() return api.type.enum.LandUseType end)
	if type(enum) == "table" then
		if tonumber(enum.COMMERCIAL) == n then return rules.COMMERCIAL end
		if tonumber(enum.INDUSTRIAL) == n then return rules.INDUSTRIAL end
		return nil
	end
	return n == 1 and rules.COMMERCIAL or n == 2 and rules.INDUSTRIAL or nil
end

-- The cargo towns can demand in this map's economy (vanilla's own test:
-- the type's category is in the economy with a land use), strawberries
-- left out (D-20261117-09: not in the unlock table): { id, key, lu, tier,
-- available, name }. nil when the economy cannot be read.
local function readCatalog()
	local cats = try(function()
		return api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId)).cargoCategories
	end)
	local rep = try(function() return api.res.cargoTypeRep end)
	if cats == nil or rep == nil then return nil end
	local all = try(function() return rep.getAll() end)
	if type(all) ~= "table" then return nil end
	local out = {}
	for id, resName in pairs(all) do
		local c = try(function() return rep.get(id) end)
		local cat = c and try(function() return c.category end)
		if type(cat) == "string" and cat ~= "" and cat ~= defs.CATEGORY then
			local entry = try(function() return cats[cat] end)
			local lus = entry and try(function() return entry.landUses end)
			local lu = nil
			for _, v in ipairs(engine.vec(lus)) do
				lu = landUse(v)
				if lu then break end
			end
			if lu then
				local available = true
				if cat == "fish" then
					-- vanilla leaves fish out while nothing produces it
					available = try(function() return api.engine.util.stock.isCargoTypeCurrentlyProduced(tonumber(id)) end) ~= false
				end
				out[#out + 1] = { id = tonumber(id), key = cat, lu = lu, tier = rules.tierOf(cat, resName), available = available,
					name = try(function() return c.name end) or cat }
			end
		end
	end
	table.sort(out, function(a, b) return a.id < b.id end)
	return out
end

-- the slot table: base's stages and late_level_demands' when it is on
local function stagesOf(ctx, catalog)
	local late = nil
	if type(ctx.isOn) == "function" and ctx.isOn("late_level_demands") == true and type(ctx.optionsOf) == "function" then
		late = ctx.optionsOf("late_level_demands")
	end
	local counts = { COMMERCIAL = 0, INDUSTRIAL = 0 }
	for _, e in ipairs(catalog or {}) do counts[e.lu] = counts[e.lu] + 1 end
	return rules.stages(late, counts, plan)
end

local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

local function year()
	return tonumber(try(function() return api.engine.util.getYear() end))
end

local function say(ctx, line)
	for i = 1, #line, LOG_CHUNK do ctx.log.info(line:sub(i, i + LOG_CHUNK - 1)) end
end

------------------------------------------------------------------------
-- game script: the commands
------------------------------------------------------------------------

local function sendNeeds(town, needs, added)
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeTownUpdateCargoNeedsCmd(town, needs, true))
		-- as vanilla, one per cargo added
		for _ = 1, #added do
			api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "NewCargoTypeDemand", {}))
		end
	end)
	return ok, err
end

local function nameList(ids, byId)
	local out = {}
	for _, id in ipairs(ids or {}) do
		local e = byId[id]
		out[#out + 1] = e and tostring(e.key) or tostring(id)
	end
	return table.concat(out, ",")
end

-- the commands of a plan sent; sent records the towns (one a month), and
-- s.pending what each should show next month
local function sendAll(ctx, s, cmds, borrowed, byId, m)
	s.sent = (type(s.sent) == "table" and s.sent.month == m) and s.sent or { month = m, towns = {} }
	s.pending = type(s.pending) == "table" and s.pending or {}
	local keys = {}
	for k in pairs(cmds) do keys[#keys + 1] = k end
	table.sort(keys)
	for _, k in ipairs(keys) do
		local c = cmds[k]
		local ok, err = sendNeeds(c.town, c.needs, c.added)
		s.sent.towns[k] = true
		if ok then
			s.pending[k] = #c.added > 0 and c.added or nil
			-- an event: a town's needs changed (no line in a month without one)
			ctx.log.info(string.format("needs of %s (town %s): +%s -%s%s", engine.nameOf(c.town), k,
				nameList(c.added, byId), nameList(c.removed, byId),
				borrowed[k] and (" (borrowed a slot: " .. nameList(borrowed[k], byId) .. ")") or ""))
		else
			ctx.log.warn(string.format("needs of %s (town %s) not sent: %s", engine.nameOf(c.town), k, tostring(err)))
		end
	end
end

-- last month's additions that the towns do not show: told once, and the
-- month's plan gives them again (the slot is still free)
local function checkTaken(ctx, s, towns, byId)
	if type(s.pending) ~= "table" then return end
	local now = {}
	for _, t in ipairs(towns) do now[tostring(t.id)] = t.needs end
	for k, ids in pairs(s.pending) do
		local needs = now[k]
		if needs then
			local missing = {}
			for _, id in ipairs(ids) do
				local found = false
				for d = 1, 3 do
					for _, x in ipairs(needs[d]) do if x == id then found = true end end
				end
				if not found then missing[#missing + 1] = id end
			end
			if #missing > 0 then
				ctx.log.warn(string.format("town %s does not demand %s a month after the command; sent again if its slot is free", k, nameList(missing, byId)))
			end
		end
	end
	s.pending = nil
end

local function notify(ctx, params)
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Notifications", "add", {
			type = NOTICE_TYPE, params = params, autoDismissDuration = NOTICE_SHOW_MS,
		}))
	end)
	if not ok then ctx.log.warn("notice not sent: " .. tostring(err)) end
	return ok
end

-- the window's next unlock (rules.nextUnlock with ids for the names)
local function nextOf(targets, s)
	local n = rules.nextUnlock(targets, s.unlocked, s.done, s.height)
	if not n then return nil end
	local ids = {}
	for _, e in ipairs(n.entries) do ids[#ids + 1] = e.id end
	return { h = n.h, ids = ids, keys = rules.keys(n.entries), soon = n.soon }
end

-- The month's look (design 4.1). s is changed; the caller saves it.
local function look(ctx, s, m, edits)
	s.month = m
	local catalog = readCatalog()
	if catalog == nil then
		if not s.noCatalog then ctx.log.warn("the economy's cargo could not be read: nothing done this month") end
		s.noCatalog = true
		return
	end
	s.noCatalog = nil
	local towns = readTowns()
	local stages = stagesOf(ctx, catalog)
	local byId = rules.index(catalog)
	checkTaken(ctx, s, towns, byId)
	local before = tonumber(s.height) or 0
	local unlock, targets = rules.step(s, towns, catalog, stages)
	if (tonumber(s.height) or 0) > before then
		ctx.log.info(string.format("town pyramid: height %d -> %d (%d towns, %d looked at)", before, s.height, #towns, rules.considered(#towns)))
	end
	local done = rules.allDone(targets, s.unlocked, s.done)
	local cmds, borrowed = rules.plan({ towns = towns, catalog = catalog, stages = stages, unlocked = s.unlocked,
		done = done, new = unlock and unlock.entry, edits = edits })
	sendAll(ctx, s, cmds, borrowed, byId, m)
	if unlock then
		local e = unlock.entry
		local last = done
		local townName = unlock.town and engine.nameOf(unlock.town) or nil
		local sent = notify(ctx, { cargo = e.name, cargoId = e.id, town = townName, level = unlock.level, last = last or nil })
		-- named as the notice's own test for its town form (notice.script.lua)
		local named = townName ~= nil and tonumber(unlock.level) ~= nil
		s.seq = (tonumber(s.seq) or 0) + 1
		local ev = { n = s.seq, month = m, year = year(), cargo = e.key, tier = e.tier, h = unlock.h,
			town = townName, town_id = unlock.town, level = unlock.level }
		local recent = type(s.events) == "table" and s.events or {}
		recent[#recent + 1] = ev
		while #recent > RECENT_MAX do table.remove(recent, 1) end
		s.events = recent
		-- the notice's form in the line: the screen shows the town's form
		-- ("<town> has reached level ...") or the plain one ("A new cargo is
		-- unlocked ..."), and an e2e reads which went out here
		ctx.log.info(string.format("unlocked %s (tier %s) at height %d%s%s; %s", tostring(e.key), tostring(e.tier), unlock.h,
			unlock.town and string.format(", %s (town %s) reached Lv%d", tostring(townName), tostring(unlock.town), unlock.level or 0) or ", a height reached before",
			last and "; every cargo is unlocked now" or "",
			not sent and "notice not sent" or (named and "notice sent, town named" or "notice sent, no town named")))
	end
	local unlockedN, targetsN = 0, #targets
	for _, e in ipairs(targets) do if s.unlocked[e.key] then unlockedN = unlockedN + 1 end end
	s.next = nextOf(targets, s)
	s.allDone = done or nil
	-- the month's numbers for the telemetry recorder (it reads the slice
	-- once a game month); the month before kept as industry_closure's
	if type(s.month_summary) == "table" and s.month_summary.month ~= m then s.month_summary_prev = s.month_summary end
	-- height: the highest reached (never lower); height_now: this month's
	-- towns' own; heights_v: rules.CONFIG_VERSION, the table's numbers
	s.month_summary = { month = m, v = { height = s.height, height_now = rules.height(towns), heights_v = rules.CONFIG_VERSION,
		done = s.done, unlocked_n = unlockedN, targets = targetsN, towns = #towns, unlocks = unlock and 1 or 0, commands = (function() local n = 0 for _ in pairs(cmds) do n = n + 1 end return n end)() } }
end

-- Strawberries' demands handed over mid-month (outbox.lua): sent at once
-- for the towns that have had no command this month (the rest wait for
-- the next month's look, one command per town a month)
local function between(ctx, s, m, edits)
	local skip, any = {}, false
	local sent = type(s.sent) == "table" and s.sent.month == m and s.sent.towns or {}
	local open = {}
	for k in pairs(edits) do
		if not sent[k] then open[k] = true; any = true end
	end
	if not any then return false end
	local catalog = readCatalog()
	if catalog == nil then return false end
	local towns = readTowns()
	for _, t in ipairs(towns) do
		if not open[tostring(t.id)] then skip[tostring(t.id)] = true end
	end
	local _, _, targets = rules.index(catalog)
	local cmds, borrowed = rules.plan({ towns = towns, catalog = catalog, stages = stagesOf(ctx, catalog), unlocked = s.unlocked or {},
		done = rules.allDone(targets, s.unlocked or {}, s.done), edits = edits, skip = skip })
	if next(cmds) == nil then return false end
	sendAll(ctx, s, cmds, borrowed, rules.index(catalog), m)
	return true
end

------------------------------------------------------------------------
-- test events
------------------------------------------------------------------------

-- one line: the height, what is unlocked, the next, and every town's slots
local function report(ctx)
	local s = ctx.state:get()
	local catalog = readCatalog() or {}
	local towns = readTowns()
	local stages = stagesOf(ctx, catalog)
	local byId, _, targets = rules.index(catalog)
	local unlocked = {}
	for _, e in ipairs(targets) do if s.unlocked and s.unlocked[e.key] then unlocked[#unlocked + 1] = e.key end end
	local n = rules.nextUnlock(targets, s.unlocked, s.done, s.height)
	local parts = { string.format("report: height %d (now %d), done %d; unlocked %s; next %s; targets %s; slots com %s ind %s;",
		tonumber(s.height) or 0, rules.height(towns), tonumber(s.done) or (rules.FIRST - 1),
		#unlocked > 0 and table.concat(unlocked, ",") or "none",
		n and string.format("h%d %s%s", n.h, rules.keys(n.entries), n.soon and " (next month)" or "") or "none",
		rules.keys(targets), table.concat(stages.COMMERCIAL, ","), table.concat(stages.INDUSTRIAL, ",")) }
	parts[#parts + 1] = string.format(" config v%d %s;", rules.CONFIG_VERSION, rules.configText())
	for _, t in ipairs(rules.ranked(towns)) do
		parts[#parts + 1] = string.format(" %s %s Lv%d com %d/%d [%s] ind %d/%d [%s];", tostring(t.name), tostring(t.id), t.level,
			#t.needs[2], rules.slots(stages, rules.COMMERCIAL, t.level), nameList(t.needs[2], byId),
			#t.needs[3], rules.slots(stages, rules.INDUSTRIAL, t.level), nameList(t.needs[3], byId))
	end
	say(ctx, table.concat(parts))
end

local function raise(ctx)
	local s = ctx.state:get()
	if ctx.state:broken() then return end
	local h = math.max(tonumber(s.height) or 0, rules.FIRST - 1) + 1
	if h > rules.LAST then
		ctx.log.info("raise_test: the pyramid is at its top already")
		return
	end
	s.height = h
	ctx.state:set(s)
	ctx.log.info(string.format("raise_test: height set to %d; its unlock comes with the next month's look", h))
end

-- level_test { town = <id>, level = <L> (the town's level + 1 when
-- left out) }: the experience short of level L sent as base's own
-- Towns/_debugAddExperience (as passenger_speed_xp sends its bonus), so
-- base's town growth levels the town up itself at its next update while
-- the game runs: its OnLevelUp, its notice and fireworks, and its demand
-- path (town_growth.script.tl), which looks at the trimmed stages only once
-- the town has had cargo delivered (cargo delivered: in the line)
local function levelTest(ctx, p)
	p = type(p) == "table" and p or {}
	local town = tonumber(p.town)
	local tcu = base(TOWN_CARGO_UTIL)
	local st = nil
	if town and tcu and engine.getComp(town, CT("TOWN")) then
		local ok, v = pcall(function() return tcu.getTownCargoState(town) end)
		st = ok and type(v) == "table" and v or nil
	end
	local level = town and levelOf(tcu, town)
	if not st or not level or not tonumber(st.experience) then
		ctx.log.info("level_test: needs a town's id, {\"town\":<id>[,\"level\":<L>]}; town " .. tostring(p.town) .. " could not be read")
		return
	end
	local target = math.min(LEVEL_TEST_MAX, math.floor(tonumber(p.level) or (level + 1)))
	local name = tostring(engine.nameOf(town))
	if target <= level then
		ctx.log.info(string.format("level_test: %s (town %d) is Lv%d already, nothing sent", name, town, level))
		return
	end
	local okB, baseExp = pcall(function()
		return api.res.genericRep.get(api.res.genericRep.find(TOWN_GROWTH_CONFIG)).data.expBaseTownLevel
	end)
	local need = rules.expFor(target, okB and baseExp or nil, tonumber(tcu.townExpScaling) or EXP_SCALING)
	if not need then
		ctx.log.info("level_test: base's experience per level could not be read, nothing sent")
		return
	end
	-- one over, so a rounding in base's level formula cannot leave it short
	local amount = math.max(1, need - math.floor(tonumber(st.experience)) + 1)
	local ok, err = pcall(function()
		api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Towns", "_debugAddExperience", { entity = town, amount = amount }))
	end)
	if not ok then
		ctx.log.warn("level_test: not sent: " .. tostring(err))
		return
	end
	ctx.log.info(string.format("level_test: %s (town %d) Lv%d -> Lv%d asked (+%d experience); cargo delivered: %s; base levels it up at its next update while the game runs",
		name, town, level, target, amount, st.cargoDelivered == true and "yes" or "no"))
end

------------------------------------------------------------------------
-- game script hooks
------------------------------------------------------------------------

-- per worker, only to skip work: one look a second at most
local lastLook = nil

F.gameScript = {
	events = { EV_REPORT, EV_RAISE, EV_LEVEL },
	-- height: the highest the pyramid reached (never lower); done: the
	-- last height whose unlock was handled; unlocked: { [category] = true };
	-- levels: { [town] = level } of the last look (the notice's town);
	-- month: the game month of the last look; sent: { month, towns } the
	-- towns given a command this month; pending: { [town] = { cargo ids } }
	-- added last look, checked at the next; next: the window's next unlock
	-- { h, ids, keys, soon }; allDone; seq, events (the last RECENT_MAX
	-- unlocks: { n, month, year, cargo, tier, h, town, town_id, level }),
	-- month_summary / month_summary_prev (the telemetry's numbers);
	-- noCatalog: the economy was unreadable (told once)
	stateVersion = 1,
	init = function(_ctx)
		return { height = 0, done = rules.FIRST - 1, unlocked = {} }
	end,
	update = function(ctx, dt)
		-- paused (dt 0): nothing is given (see the head of the file)
		if not (tonumber(dt) and dt > 0) then return end
		local now = os.time()
		if lastLook == now then return end
		lastLook = now
		local m = monthOf(engine.gameTime())
		if m == nil then return end
		local s = ctx.state:get()
		if ctx.state:broken() then return end
		local edits = outbox.edits(ctx.peek and ctx.peek("strawberries"))
		if m ~= s.month then
			look(ctx, s, m, edits)
			ctx.state:set(s)
		elseif next(edits) ~= nil and between(ctx, s, m, edits) then
			ctx.state:set(s)
		end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= EV_REPORT and name ~= EV_RAISE and name ~= EV_LEVEL then return nil end
		if not devTests.on(ctx) then
			devTests.refuse(name)
			return nil
		end
		if name == EV_REPORT then report(ctx)
		elseif name == EV_RAISE then raise(ctx)
		else levelTest(ctx, param) end
		return nil
	end,
	-- nothing to undo: the demands given stay (a town's needs are its own
	-- once given), and vanilla's stages come back with the next load
	onDisable = function(_ctx)
		lastLook = nil
	end,
}

return F
