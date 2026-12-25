-- industry_unlock: vanilla's demand stages past Lv0 taken off at load, the
-- monthly look (height, unlock, one needs command per town and month),
-- strawberries' demand carried in that command, the notice and the test
-- events (D-20261129-02)
local T = ...

local f = T.feature("industry_unlock")
local late = T.feature("late_level_demands")
local rules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
local outbox = require "hummer_age_of_mobility::/features/industry_unlock/outbox.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local ID = "hummer_age_of_mobility"
local NOTICE = "hummer_age_of_mobility::/features/industry_unlock/notice.script"

-- os.time as the tests move it (the feature looks once a real second)
local realTime = os.time
local now = 3000000
os.time = function() return now end

-- subarctic's cargo (design 2.2): id, category, land use (1 com, 2 ind)
local CARGO = {
	{ 1, "fish", 1 }, { 2, "meat", 1 }, { 3, "planks", 2 }, { 4, "cement", 2 }, { 5, "fuel", 2 },
	{ 6, "beverages", 1 }, { 7, "tinned_food", 1 }, { 8, "furniture", 2 },
	{ 9, "books", 1 }, { 10, "clothes", 1 }, { 11, "tools", 2 }, { 12, "machines", 2 },
	{ 13, "vehicles", 2 },
	-- strawberries: AoM's, outside the unlock table
	{ 42, "strawberries", 1 },
	-- grain: no land use, never demanded
	{ 20, "grain", nil },
}
local BEV, FURN, STRAW = 6, 8, 42

local function ud(t) return T.mock.userdata(t) end

local function needsUd(needs)
	local d = {}
	for k = 1, 3 do
		local list = {}
		for i, id in ipairs(needs[k] or {}) do list[i] = ud({ id, 1 }) end
		d[k] = ud(list)
	end
	return ud(d)
end

-- towns 101.. with levels; each starts with meat and planks (vanilla's
-- Lv0); commands do what they ask unless w.needsWork is false
local function game(levels, opts)
	opts = opts or {}
	local w = T.mock.world()
	w.modParams = opts.modParams or {}
	w.levels = {}
	for i, l in ipairs(levels) do
		local id = 100 + i
		w.levels[id] = l
		w.add(id, "TOWN", { cargoNeeds = needsUd(opts.needs and opts.needs[i] or { {}, { 2 }, { 3 } }) })
		local x = i * 10000
		w.components[id].BOUNDING_VOLUME = { bbox = { min = { x = x - 100, y = -100 }, max = { x = x + 100, y = 100 } } }
	end
	w.modules["/game_mechanics/towns/town_cargo_util.tl"] = {
		getTownCargoState = function(t) return { experience = w.levels[t], cargoDelivered = w.delivered and w.delivered[t] or nil } end,
		getLevelAndFraction = function(e) return e end,
	}
	local cats = {}
	for _, c in ipairs(CARGO) do
		if c[3] then cats[c[2]] = { tier = 0, landUses = ud({ c[3] }) } end
	end
	cats.grain = { tier = 0, landUses = ud({}) }
	api.res.economyRep = { find = function() return 1 end, get = function() return { cargoCategories = cats } end }
	api.res.getBaseConfig = function() return { economyId = "subarctic" } end
	api.res.cargoTypeRep = {
		getAll = function()
			local out = {}
			for _, c in ipairs(CARGO) do out[c[1]] = c[2] .. ".cargo" end
			return out
		end,
		get = function(id)
			for _, c in ipairs(CARGO) do if c[1] == id then return { category = c[2], name = "N:" .. c[2] } end end
			return nil
		end,
	}
	api.engine.util.stock = { isCargoTypeCurrentlyProduced = function() return true end }
	api.cmd.makeTownUpdateCargoNeedsCmd = function(t, needs, all)
		if w.needsWork ~= false then
			local d = {}
			for k = 1, 3 do d[k] = needs[k] or {} end
			w.components[t].TOWN.cargoNeeds = needsUd(d)
		end
		return { kind = "needs", town = t, needs = needs, all = all }
	end
	w.year = 1920
	w.names = opts.names or { "industry_unlock" }
	w.tick = function(dt)
		now = now + 1
		T.worker(w.names, w).update(nil, w.state, dt == nil and 1 or dt)
	end
	-- a month on, and the look
	w.month = function()
		w.gameTime = w.gameTime + 100
		w.tick()
	end
	w.event = function(name, p)
		return T.worker(w.names, w).handleEvent(nil, w.state, "", ID, name, p)
	end
	w.kinds = function(kind)
		local out = {}
		for _, c in ipairs(w.sent) do if c.kind == kind then out[#out + 1] = c end end
		return out
	end
	w.events = function(name)
		local out = {}
		for _, c in ipairs(w.sent) do if c.kind == "event" and c.name == name then out[#out + 1] = c end end
		return out
	end
	w.needs = function(town, k)
		local out = {}
		local d = w.components[town].TOWN.cargoNeeds[k]
		for i = 1, #d do out[i] = d[i][1] end
		return out
	end
	return w
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.industry_unlock or {}
end

local function has(list, id)
	for _, x in ipairs(list) do if x == id then return true end end
	return false
end

------------------------------------------------------------------------
-- load time
------------------------------------------------------------------------

local function economy()
	local c = {}
	for i = 1, 6 do c["com" .. i] = { tier = 1, landUses = { "COMMERCIAL" } } end
	for i = 1, 7 do c["ind" .. i] = { tier = 1, landUses = { "INDUSTRIAL" } } end
	return { cargoCategories = c, townLevels2CargoInfos = {
		[0] = { { landUseType = "COMMERCIAL", maxTier = 1 }, { landUseType = "INDUSTRIAL", maxTier = 1 } },
		[5] = { { landUseType = "COMMERCIAL" } }, [7] = { { landUseType = "INDUSTRIAL" } },
		[9] = { { landUseType = "COMMERCIAL" } }, [11] = { { landUseType = "INDUSTRIAL" } },
	} }
end

local function levelsOf(levels)
	local out = {}
	for k in pairs(levels) do out[#out + 1] = k end
	table.sort(out)
	return table.concat(out, ",")
end

T.test("options: on by default", function()
	T.eq(T.options({ f }, {}).industry_unlock.enabled, true)
end)

T.test("load: after late_level_demands, vanilla keeps only Lv0; the stages moved match the run-time slots", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ late, f }, T.options({ late, f }, {}), addModifier)
	local d = w.applyModifiers("loadEconomy", "economy/subarctic.eco.lua", economy())
	T.eq(levelsOf(d.townLevels2CargoInfos), "0")
	T.eq(#d.townLevels2CargoInfos[0], 2)
	-- what the game script works out again from the same settings
	local plan = require "hummer_age_of_mobility::/features/late_level_demands/plan.lua"
	local o = T.options({ late }, {}).late_level_demands
	local st = rules.stages(o, { COMMERCIAL = 6, INDUSTRIAL = 7 }, plan)
	local parts = {}
	local all = {}
	for lu, list in pairs(st) do for _, l in ipairs(list) do if l > 0 then all[#all + 1] = { l, lu == "COMMERCIAL" and "COM" or "IND" } end end end
	table.sort(all, function(a, b) return a[1] < b[1] end)
	for _, x in ipairs(all) do parts[#parts + 1] = x[1] .. "=" .. x[2] end
	T.eq(w.logsWith("AoM's slots " .. table.concat(parts, ",")), 1)
end)

T.test("load: industry_unlock off: late_level_demands' stages stay as before (vanilla picks their cargo)", function()
	local w = T.mock.world()
	local opts = T.options({ late, f }, { [registry.paramKey("industry_unlock")] = 1 })
	T.eq(opts.industry_unlock.enabled, false)
	T.dispatch.installModifiers({ late, f }, opts, addModifier)
	local d = w.applyModifiers("loadEconomy", "economy/subarctic.eco.lua", economy())
	T.eq(levelsOf(d.townLevels2CargoInfos), "0,5,7,9,11,12,14,16,18,20,22,24")
	-- the same as late_level_demands alone
	local w2 = T.mock.world()
	T.dispatch.installModifiers({ late }, T.options({ late }, {}), addModifier)
	local d2 = w2.applyModifiers("loadEconomy", "economy/subarctic.eco.lua", economy())
	T.eq(levelsOf(d2.townLevels2CargoInfos), levelsOf(d.townLevels2CargoInfos))
end)

T.test("load: odd data passes unchanged", function()
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	local d = w.applyModifiers("loadEconomy", "x.eco.lua", { cargoCategories = {} })
	T.eq(d.townLevels2CargoInfos, nil)
	T.eq(w.logsWith("no townLevels2CargoInfos"), 1)
end)

------------------------------------------------------------------------
-- the monthly look
------------------------------------------------------------------------

T.test("paused (dt 0): nothing is looked at nor sent", function()
	local w = game({ 5, 4, 3, 2 })
	w.gameTime = 100
	w.tick(0)
	T.eq(#w.sent, 0)
	T.eq(slice(w).month, nil)
	-- running again: the look
	w.tick(1)
	T.eq(slice(w).month, 1)
end)

T.test("unlock month: one cargo, every town with room gets it, NewCargoTypeDemand per cargo, a notice naming the town", function()
	local w = game({ 5, 4, 3, 2 })
	w.levels[101] = 4
	w.month()
	T.eq(slice(w).height, 0)
	T.eq(#w.kinds("needs"), 0, "nothing to give below height 5")
	w.levels[101] = 5
	w.month()
	local s = slice(w)
	T.eq(s.height, 5); T.eq(s.done, 5)
	-- equal free slots (Lv5 commercial only): beverages, the first in order
	T.truthy(s.unlocked.beverages)
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1, "the one town with a commercial slot")
	T.eq(cmds[1].town, 101); T.eq(cmds[1].all, true)
	T.truthy(has(w.needs(101, 2), BEV))
	T.eq(#w.events("NewCargoTypeDemand"), 1)
	local n = w.events("add")
	T.eq(#n, 1)
	T.eq(n[1].p.type, NOTICE)
	T.eq(n[1].p.params.town, "e101"); T.eq(n[1].p.params.level, 5); T.eq(n[1].p.params.cargoId, BEV)
	T.eq(w.logsWith("unlocked beverages (tier 2) at height 5, e101 (town 101) reached Lv5; notice sent, town named"), 1)
	T.eq(w.logsWith("town pyramid: height 0 -> 5"), 1)
	-- the telemetry's record
	T.eq(s.events[1].cargo, "beverages"); T.eq(s.events[1].h, 5); T.eq(s.events[1].year, 1920)
	T.eq(s.events[1].town, "e101"); T.eq(s.events[1].town_id, 101)
	local v = s.month_summary.v
	T.eq(v.height, 5); T.eq(v.height_now, 5); T.eq(v.unlocked_n, 1); T.eq(v.unlocked, nil, "renamed unlocked_n")
	T.eq(v.targets, 8); T.eq(v.heights_v, rules.CONFIG_VERSION)
	-- the next month: nothing new, nothing sent
	local sent = #w.sent
	w.month()
	T.eq(#w.sent, sent)
	T.eq(slice(w).month_summary_prev.month, 2)
end)

T.test("no free slot: the highest town borrows", function()
	-- strawberries fill the Lv5 slots: no room anywhere, the top town takes
	-- it as an extra
	local w = game({ 6, 5, 4, 3 }, { needs = { { {}, { 2, STRAW }, { 3 } }, { {}, { 2, STRAW }, { 3 } }, { {}, { 2 }, { 3 } }, { {}, { 2 }, { 3 } } } })
	w.month()
	local s = slice(w)
	T.eq(s.height, 6)
	T.truthy(s.unlocked.beverages)
	T.truthy(has(w.needs(101, 2), BEV), "the top town borrows")
	T.eq(w.logsWith("borrowed a slot: beverages"), 1)
	T.eq(#w.kinds("needs"), 1)
end)

T.test("a demand made before its unlock comes off (vanilla's Lv0 stage)", function()
	local w = game({ 3, 2 }, { needs = { { {}, { 2, 9 }, { 3 } }, { {}, { 2 }, { 3 } } } })
	w.month()
	T.eq(has(w.needs(101, 2), 9), false)
	T.eq(w.logsWith("-books"), 1)
end)

T.test("a command the town did not take: told next month and given again", function()
	local w = game({ 5, 4, 3, 2 })
	w.needsWork = false
	w.month()
	T.eq(#w.kinds("needs"), 1)
	w.month()
	T.eq(w.logsWith("does not demand beverages a month after the command"), 1)
	T.eq(#w.kinds("needs"), 2, "sent again")
	w.needsWork = true
	w.month()
	T.truthy(has(w.needs(101, 2), BEV))
end)

T.test("heights in a jump: one unlock a month, only the first notice names its town", function()
	local w = game({ 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 })
	-- a look first, then the towns rise (a notice names a town that rose)
	w.month()
	for i, l in ipairs({ 8, 7, 6, 5, 4, 3, 2, 1 }) do w.levels[100 + i] = l end
	for _ = 1, 5 do w.month() end
	local s = slice(w)
	T.eq(s.height, 8); T.eq(s.done, 8)
	local n = w.events("add")
	T.eq(#n, 4)
	T.truthy(n[1].p.params.town)
	for i = 2, 4 do T.eq(n[i].p.params.town, nil) end
	T.eq(n[4].p.params.last, nil)
	T.eq(#s.events, 4)
end)

T.test("the last cargo: the notice says so; then the start's cargo may fill free slots", function()
	local w = game({ 12, 11, 10, 10, 9, 8, 7, 6 })
	for _ = 1, 8 do w.month() end
	local s = slice(w)
	T.eq(s.allDone, true)
	local n = w.events("add")
	T.eq(#n, 8)
	T.eq(n[8].p.params.last, true)
	T.eq(n[8].p.params.cargoId, 13, "vehicles last")
	T.eq(s.next, nil)
end)

T.test("one command per town a month: strawberries' demand rides in it", function()
	local w = game({ 5, 4, 3, 2 })
	-- strawberries' slice as it hands its demand over (outbox.lua)
	local straw = T.feature("strawberries")
	w.state.data = w.state.data or { f = {}, v = {}, core = { on = {}, subs = {} } }
	w.state.data.f = w.state.data.f or {}
	w.state.data.v = w.state.data.v or {}
	w.state.data.f.strawberries = { needsEdits = { ["101"] = { c = STRAW, add = true } } }
	w.state.data.v.strawberries = straw.gameScript.stateVersion
	w.names = { "industry_unlock", "strawberries" }
	w.modParams = { strawberries = 1 }
	w.month()
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1, "one command for town 101")
	T.truthy(has(cmds[1].needs[2], STRAW))
	-- strawberries take the Lv5 slot: beverages borrows one more
	T.truthy(has(cmds[1].needs[2], BEV))
end)

T.test("mid-month: a handed-over demand goes at once to a town without a command this month, else waits", function()
	local w = game({ 5, 4, 3, 2 })
	local straw = T.feature("strawberries")
	w.month()
	T.eq(#w.kinds("needs"), 1)
	-- the town had its command this month: the demand waits
	w.state.data.f.strawberries = { needsEdits = { ["101"] = { c = STRAW, add = true } } }
	w.state.data.v.strawberries = straw.gameScript.stateVersion
	w.names = { "industry_unlock", "strawberries" }
	w.modParams = { strawberries = 1 }
	w.tick()
	T.eq(#w.kinds("needs"), 1)
	-- another town: at once
	w.state.data.f.strawberries = { needsEdits = { ["102"] = { c = STRAW, add = true } } }
	w.tick()
	T.eq(#w.kinds("needs"), 2)
	T.truthy(has(w.needs(102, 2), STRAW))
	-- and not again in the same month
	w.tick()
	T.eq(#w.kinds("needs"), 2)
end)

T.test("strawberries with industry_unlock on: its demand is handed over, never sent by itself", function()
	local s = {}
	local ctxOn = { isOn = function(id) return id == "industry_unlock" end }
	T.eq(outbox.routed(ctxOn), true)
	T.eq(outbox.routed({ isOn = function() return false end }), false)
	T.eq(outbox.routed(nil), false)
	outbox.record(s, 101, STRAW, true)
	T.eq(outbox.edits(s)["101"].c, STRAW)
	T.eq(next(outbox.edits(nil)), nil)
	-- laid over: added once; a take-off removes it
	local o = outbox.overlay({ {}, { 2 }, {} }, { c = STRAW, add = true })
	T.eq(table.concat(o[2], ","), "2," .. STRAW)
	T.eq(#outbox.overlay({ {}, { 2, STRAW }, {} }, { c = STRAW, add = false })[2], 1)
	-- dropped once the town shows it, kept while it does not
	T.eq(outbox.clearTaken(s, function() return { {}, { 2 }, {} } end), false)
	T.truthy(s.needsEdits)
	T.eq(outbox.clearTaken(s, function() return { {}, { 2, STRAW }, {} } end), true)
	T.eq(s.needsEdits, nil)
end)

T.test("strawberries' hand demand with industry_unlock on: no command of its own, one by industry_unlock", function()
	local w = game({ 3, 2, 1, 1 })
	w.names = { "strawberries", "industry_unlock", "dev_tests" }
	w.modParams = { dev_tests = 2 }
	local straw = T.feature("strawberries")
	T.worker(w.names, w).handleEvent(nil, w.state, "", ID, "strawberries.demand", { town = 102 })
	w.gameTime = 50
	w.tick()
	-- the same call: strawberries recorded it, industry_unlock sent it
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1)
	T.eq(cmds[1].town, 102)
	T.truthy(has(w.needs(102, 2), STRAW))
	T.eq(straw ~= nil, true)
	w.tick()
	-- the edit dropped once the town shows it
	T.eq(w.state.data.f.strawberries.needsEdits, nil)
	T.eq(#w.kinds("needs"), 1)
end)

T.test("strawberries with industry_unlock listed but off: its own command, and a handed-over demand dropped", function()
	local w = game({ 3, 2, 1, 1 })
	w.names = { "strawberries", "industry_unlock", "dev_tests" }
	w.modParams = { dev_tests = 2, [registry.paramKey("industry_unlock")] = 1 }
	local straw = T.feature("strawberries")
	-- a demand handed over while industry_unlock was on
	w.state.data = { f = { strawberries = { needsEdits = { ["101"] = { c = STRAW, add = true } } } },
		v = { strawberries = straw.gameScript.stateVersion }, core = { on = {}, subs = {} } }
	T.worker(w.names, w).handleEvent(nil, w.state, "", ID, "strawberries.demand", { town = 102 })
	w.gameTime = 50
	w.tick()
	T.eq(w.state.data.f.strawberries.needsEdits, nil, "dropped: strawberries send their own now")
	local cmds = w.kinds("needs")
	T.eq(#cmds, 1)
	T.eq(cmds[1].town, 102)
	T.truthy(has(w.needs(102, 2), STRAW))
	T.eq(w.state.data.f.industry_unlock, nil, "industry_unlock did nothing")
end)

------------------------------------------------------------------------
-- test events
------------------------------------------------------------------------

T.test("test events: refused while the development test tools are off", function()
	local w = game({ 5 })
	w.event("industry_unlock.raise_test", {})
	T.eq(slice(w).height, nil)
	T.truthy(w.logsWith("industry_unlock.raise_test") >= 1)
end)

T.test("test events: raise one step (its unlock at the next look), report in one line", function()
	local w = game({ 3, 2, 1 }, { modParams = { dev_tests = 2 } })
	w.names = { "industry_unlock", "dev_tests" }
	w.month()
	T.eq(slice(w).height, 0)
	w.event("industry_unlock.raise_test", {})
	T.eq(slice(w).height, 5)
	T.eq(w.logsWith("raise_test: height set to 5"), 1)
	w.month()
	T.truthy(slice(w).unlocked.beverages)
	local n = w.events("add")
	T.eq(n[1].p.params.town, nil, "a forced height names no town")
	T.eq(w.logsWith("a height reached before; notice sent, no town named"), 1)
	-- the record keeps the height reached and this month's own apart
	T.eq(slice(w).month_summary.v.height, 5); T.eq(slice(w).month_summary.v.height_now, 0)
	T.eq(slice(w).events[1].town_id, nil)
	w.event("industry_unlock.report_test", {})
	T.eq(w.logsWith("report: height 5 (now 0), done 5; unlocked beverages; next h6 furniture,tinned_food;"), 1)
	T.eq(w.logsWith("config v" .. rules.CONFIG_VERSION .. " share 0.8 max 8; 5=5,4,3,2,1,1,1,1;"), 1)
	T.eq(w.logsWith("e101 101 Lv3 com 2/1 [meat,beverages] ind 1/1 [planks];"), 1)
	for _ = 1, 8 do w.event("industry_unlock.raise_test", {}) end
	T.eq(slice(w).height, 12)
	T.eq(w.logsWith("at its top already"), 1)
end)

T.test("unlock line: a notice the engine refused is said so", function()
	local w = game({ 3, 2, 1 }, { modParams = { dev_tests = 2 } })
	w.names = { "industry_unlock", "dev_tests" }
	api.cmd.sendCommand = function(c)
		if type(c) == "table" and c.name == "add" then error("refused") end
		w.sent[#w.sent + 1] = c
	end
	w.month()
	w.event("industry_unlock.raise_test", {})
	w.month()
	T.truthy(slice(w).unlocked.beverages)
	T.eq(w.logsWith("at height 5, a height reached before; notice not sent"), 1)
end)

T.test("test events: level_test sends base's own experience event for the level asked", function()
	local w = game({ 3, 2 }, { modParams = { dev_tests = 2 } })
	w.names = { "industry_unlock", "dev_tests" }
	api.res.genericRep = { find = function(n) return n end, get = function(n)
		if n == "::/game_mechanics/towns/town_growth_config.res" then return { data = { expBaseTownLevel = 1000 } } end
		return nil
	end }
	w.delivered = { [101] = true }
	w.event("industry_unlock.level_test", { town = 101, level = 5 })
	local ev = w.events("_debugAddExperience")
	T.eq(#ev, 1)
	T.eq(ev[1].id, "Towns"); T.eq(ev[1].p.entity, 101)
	-- Lv5 costs 1000 x (1.5^4 - 1) / 0.5 = 8125; the town has 3, one over
	T.eq(ev[1].p.amount, 8125 - 3 + 1)
	T.eq(w.logsWith("level_test: e101 (town 101) Lv3 -> Lv5 asked (+8123 experience); cargo delivered: yes"), 1)
	-- no level: one up; a town with no cargo yet says so
	w.event("industry_unlock.level_test", { town = 102 })
	ev = w.events("_debugAddExperience")
	T.eq(#ev, 2); T.eq(ev[2].p.amount, rules.expFor(3, 1000, 1.5) - 2 + 1)
	T.eq(w.logsWith("Lv2 -> Lv3 asked"), 1); T.eq(w.logsWith("cargo delivered: no"), 1)
	-- at that level already, no town, an unknown town: nothing sent
	w.event("industry_unlock.level_test", { town = 101, level = 2 })
	T.eq(w.logsWith("is Lv3 already, nothing sent"), 1)
	w.event("industry_unlock.level_test", nil)
	w.event("industry_unlock.level_test", { town = 999 })
	T.eq(w.logsWith("level_test: needs a town's id"), 2)
	T.eq(#w.events("_debugAddExperience"), 2)
	-- base's config unreadable: nothing sent
	api.res.genericRep = nil
	w.event("industry_unlock.level_test", { town = 101, level = 9 })
	T.eq(w.logsWith("could not be read, nothing sent"), 1)
	T.eq(#w.events("_debugAddExperience"), 2)
end)

T.test("test events: level_test refused while the development test tools are off", function()
	local w = game({ 3 })
	w.event("industry_unlock.level_test", { town = 101, level = 5 })
	T.eq(#w.events("_debugAddExperience"), 0)
	T.truthy(w.logsWith("industry_unlock.level_test") >= 1)
end)

------------------------------------------------------------------------
-- the notice
------------------------------------------------------------------------

T.test("notice: the town's form, the plain form, the last line; strings agree", function()
	local N = T.mock.useFn("hummer_age_of_mobility::/features/industry_unlock/notice.script@build")
	local g = N({ cargo = "Tools", cargoId = 999, town = "Leeds", level = 9 }, "en")
	T.eq(g.title, "New industry")
	T.eq(g.description, "Leeds has reached level 9, which unlocks a new cargo: Tools. Industries that make it will appear on the map soon.")
	g = N({ cargo = "Vehicles", last = true }, "ja")
	T.eq(g.description, "Vehicles が解禁されました。まもなく、その産業が地図に現れます。これで、すべての貨物が解禁されました。")
	T.eq(N(nil, "en"), nil)
	local M = require "hummer_age_of_mobility::/features/industry_unlock/notice.script.lua"
	for k, v in pairs(M.FALLBACK) do
		T.eq(f.strings[k].ja, v.ja, k); T.eq(f.strings[k].en, v.en, k)
	end
	local res = io.open(T.root .. "/content/features/industry_unlock/notice.res.lua"):read("*a")
	T.truthy(res:find(registry.stringKey("industry_unlock", "notice_label"), 1, true), "the res file's label key")
end)

------------------------------------------------------------------------
-- the AoM window
------------------------------------------------------------------------

local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"

-- (the section itself: aom_window_values_test.lua)
T.test("window: the pyramid's two rule rows only while the feature is on", function()
	local growth
	for _, t in ipairs(tabs.TABS) do if t.key == "growth" then growth = t end end
	local rows = 0
	for _, g in ipairs(growth.groups) do
		for _, r in ipairs(g.rows) do
			if r.needs and r.needs[1] == "industry_unlock" then
				rows = rows + 1
				T.truthy(r.whenOn, r.cond.en .. ": the row asks for the feature on")
			end
		end
	end
	T.eq(rows, 2)
	local function shown(on)
		local input = {
			lang = "en", towns = {},
			tr = function(_, _, fb) return type(fb) == "table" and (fb.en or "") or tostring(fb or "") end,
			isOn = function(id) if id == "industry_unlock" then return on end return false end,
		}
		local ok, blocks = pcall(view.ruleTab, input, function(k) return tabs.UI[k] and tabs.UI[k].en or k end, growth, {}, "now")
		T.truthy(ok, tostring(blocks))
		local n = 0
		for _, b in ipairs(blocks) do
			if b.kind == "rule" and (b.cond == "The town pyramid" or b.cond == "Demand for unlocked cargo") then n = n + 1 end
		end
		return n
	end
	T.eq(shown(true), 2)
	T.eq(shown(false), 0)
	T.eq(view.allOn({ isOn = function() return true end }, { "a" }), true)
	T.eq(view.allOn({ isOn = function() return nil end }, { "a" }), false)
end)

T.test("teardown: os.time back", function()
	os.time = realTime
end)
