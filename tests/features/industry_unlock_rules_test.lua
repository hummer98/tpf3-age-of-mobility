-- industry_unlock/rules.lua: the town pyramid's height, the unlock order
-- and the towns' slots (D-20261129-02, the design's 4th edition 2.1-2.3)
local T = ...

local rules = require "hummer_age_of_mobility::/features/industry_unlock/rules.lua"
local plan = require "hummer_age_of_mobility::/features/late_level_demands/plan.lua"

local C, I = rules.COMMERCIAL, rules.INDUSTRIAL

-- the climates' cargo (design 2.2, the game's economy.zip): ids from 1
local CARGO = {
	fish = { C, 0 }, vegetables = { C, 0 }, meat = { C, 1 },
	planks = { I, 1 }, cement = { I, 1 }, fuel = { I, 1 }, bricks = { I, 1 },
	beverages = { C, 2 }, tinned_food = { C, 2 }, furniture = { I, 2 },
	books = { C, 3 }, clothes = { C, 3 }, tools = { I, 3 }, machines = { I, 3 },
	vehicles = { I, 4 },
}
local CLIMATES = {
	subarctic = { "fish", "meat", "planks", "cement", "fuel", "beverages", "tinned_food", "furniture", "books", "clothes", "tools", "machines", "vehicles" },
	temperate = { "fish", "vegetables", "meat", "planks", "fuel", "bricks", "beverages", "tinned_food", "furniture", "clothes", "tools", "machines", "vehicles" },
	dry = { "vegetables", "meat", "planks", "fuel", "bricks", "beverages", "tinned_food", "furniture", "clothes", "tools", "machines", "vehicles" },
	tropic = { "fish", "vegetables", "meat", "planks", "fuel", "tinned_food", "furniture", "clothes", "tools", "machines", "vehicles" },
}
local ID = {}
do
	local keys = {}
	for k in pairs(CARGO) do keys[#keys + 1] = k end
	table.sort(keys)
	for i, k in ipairs(keys) do ID[k] = i end
end

local function catalog(climate)
	local out = {}
	for _, k in ipairs(CLIMATES[climate or "subarctic"]) do
		out[#out + 1] = { id = ID[k], key = k, lu = CARGO[k][1], tier = CARGO[k][2], available = true }
	end
	return out
end

-- towns from levels: { id = 100 + i, level, needs = start cargo }
local function towns(levels, needs)
	local out = {}
	for i, l in ipairs(levels) do
		out[i] = { id = 100 + i, name = "t" .. i, level = l,
			needs = needs and needs[i] or { {}, { ID.meat }, { ID.planks } } }
	end
	return out
end

local function has(list, id)
	for _, x in ipairs(list or {}) do if x == id then return true end end
	return false
end

------------------------------------------------------------------------
-- the pyramid
------------------------------------------------------------------------

T.test("considered: the top 8 in 10 rounded up, at most 8; 0 for no towns", function()
	T.eq(rules.considered(0), 0)
	T.eq(rules.considered(nil), 0)
	T.eq(rules.considered(1), 1)
	T.eq(rules.considered(2), 2)
	T.eq(rules.considered(4), 4)
	T.eq(rules.considered(5), 4)
	T.eq(rules.considered(8), 7)
	T.eq(rules.considered(10), 8)
	T.eq(rules.considered(25), 8)
end)

T.test("height: the design's records (hard-2 1940 = 9, 1920-hard 1929 = 8, 1900-ingame 1916 = 7)", function()
	T.eq(rules.height(towns({ 11, 10, 8, 7, 6, 5, 5, 3, 2, 1 })), 9)
	T.eq(rules.height(towns({ 8, 7, 6, 6, 5, 3, 2, 1, 1, 0 })), 8)
	local t = towns({ 9, 6, 5, 4, 4, 3, 3, 3 })
	for i = 9, 25 do t[i] = { id = 100 + i, level = 2, needs = { {}, {}, {} } } end
	T.eq(rules.height(t), 7)
	-- hard-2: only the 8th town short of height 10 (Lv3 -> 4)
	T.eq(rules.height(towns({ 11, 10, 8, 7, 6, 5, 5, 4, 2, 1 })), 10)
end)

T.test("height: no town, one town, a top-heavy map, more than 8 towns", function()
	T.eq(rules.height({}), 0)
	T.eq(rules.height(nil), 0)
	-- one town: the first column only
	T.eq(rules.height(towns({ 12 })), 12)
	T.eq(rules.height(towns({ 4 })), 0)
	-- one big town on a 10-town map is no pyramid
	T.eq(rules.height(towns({ 15, 1, 1, 1, 1, 1, 1, 1, 1, 1 })), 0)
	T.eq(rules.height(towns({ 15, 4, 3, 2, 1, 1, 1, 1, 0, 0 })), 5)
	-- the towns past the 8th do not count
	local many = towns({ 12, 11, 10, 10, 9, 8, 7, 6 })
	for i = 9, 30 do many[i] = { id = 100 + i, level = 0, needs = { {}, {}, {} } } end
	T.eq(rules.height(many), 12)
	-- the order the towns come in does not matter
	T.eq(rules.height(towns({ 3, 5, 11, 7, 10, 5, 6, 8, 1, 2 })), 9)
end)

T.test("rows: the next height's levels against the towns, shortfalls marked", function()
	local r = rules.rows(towns({ 11, 10, 8, 7, 6, 5, 5, 3, 2, 1 }), 10)
	T.eq(#r, 8)
	T.eq(r[1].rank, 1); T.eq(r[1].need, 10); T.eq(r[1].level, 11); T.eq(r[1].short, 0)
	T.eq(r[8].need, 4); T.eq(r[8].level, 3); T.eq(r[8].short, 1); T.eq(r[8].name, "t8")
	T.eq(#rules.rows(towns({ 5, 4 }), 5), 2)
	T.eq(#rules.rows({}, 5), 0)
	T.eq(#rules.rows(towns({ 5 }), 13), 0)
end)

T.test("trigger: the town that rose to exactly its row's level, the lowest rank first", function()
	local t = towns({ 11, 10, 8, 7, 6, 5, 5, 4, 2, 1 })
	-- the 8th town grew 3 -> 4: that one built height 10
	local prev = { ["101"] = 11, ["102"] = 10, ["103"] = 8, ["104"] = 7, ["105"] = 6, ["106"] = 5, ["107"] = 5, ["108"] = 3 }
	T.eq(rules.trigger(t, 10, prev).id, 108)
	-- no history: one exactly at its level, the lowest rank
	T.eq(rules.trigger(t, 10, nil).id, 108)
	-- nobody exact and nobody rose: the top town
	T.eq(rules.trigger(towns({ 15 }), 12, { ["101"] = 15 }).id, 101)
	T.eq(rules.trigger({}, 5, nil), nil)
end)

------------------------------------------------------------------------
-- the unlocks
------------------------------------------------------------------------

-- every height from 5 to 12 one month at a time; the keys unlocked, "-"
-- for a height without one
local function ladder(climate)
	local s = { height = 0, done = rules.FIRST - 1, unlocked = {} }
	local out = {}
	local cat = catalog(climate)
	for h = rules.FIRST, rules.LAST do
		s.height = h
		local u = rules.step(s, towns({}), cat, rules.stages())
		out[#out + 1] = u and u.entry.key or "-"
	end
	return table.concat(out, " "), s
end

T.test("unlocks: one a height, tier 2 from 5, tier 3 from 8, vehicles at 12 (subarctic: 8)", function()
	local seq, s = ladder("subarctic")
	T.eq(seq, "beverages furniture tinned_food books clothes machines tools vehicles")
	local _, _, targets = rules.index(catalog("subarctic"))
	T.eq(#targets, 8)
	T.eq(rules.allDone(targets, s.unlocked, s.done), true)
end)

T.test("unlocks: climates with fewer cargo leave heights empty, vehicles never early", function()
	-- temperate and dry: 7 (no books), height 11 unlocks nothing
	T.eq(ladder("temperate"), "beverages furniture tinned_food clothes machines tools - vehicles")
	T.eq(ladder("dry"), "beverages furniture tinned_food clothes machines tools - vehicles")
	-- tropic: 6, heights 7 and 11 empty
	T.eq(ladder("tropic"), "furniture tinned_food - clothes machines tools - vehicles")
end)

T.test("unlocks: the tiers in order and vehicles last whatever the free slots", function()
	local s = { height = 12, done = 4, unlocked = {} }
	local tiers = {}
	for _ = 1, 10 do
		local u = rules.step(s, towns({ 12, 11, 10, 10, 9, 8, 7, 6 }), catalog(), rules.stages())
		if u then tiers[#tiers + 1] = u.entry.tier end
	end
	T.eq(table.concat(tiers, ","), "2,2,2,3,3,3,3,4")
end)

T.test("unlocks: a jump of several heights unlocks one a month; only the first names its town", function()
	-- the last look: the 7th town (the last of the 7 looked at) one level
	-- lower (it rose this month)
	local s = { height = 0, done = 4, unlocked = {}, levels = { ["107"] = 1 } }
	local t = towns({ 8, 7, 6, 5, 4, 3, 2, 1 })
	local u = rules.step(s, t, catalog(), rules.stages())
	T.eq(s.height, 8)
	T.eq(u.h, 5); T.eq(u.town, 107, "the first names the town that rose")
	local names = {}
	for _ = 1, 4 do
		local v = rules.step(s, t, catalog(), rules.stages())
		names[#names + 1] = v and tostring(v.h) .. (v.town and "+" or "") or "nil"
	end
	T.eq(table.concat(names, ","), "6,7,8,nil")
end)

T.test("unlocks: a height without cargo passed in the month still lets the next name its town", function()
	-- tropic: height 7 has nothing; reaching 7 and 8 together, 8's unlock
	-- is this month's and names the town
	local s = { height = 6, done = 6, unlocked = { furniture = true, tinned_food = true }, levels = { ["101"] = 7 } }
	local u = rules.step(s, towns({ 8, 7, 6, 5, 4, 3, 2, 1 }), catalog("tropic"), rules.stages())
	T.eq(u.h, 8); T.eq(u.town, 101)
end)

T.test("unlocks: no town rose since the last look (or no last look): the notice names none", function()
	-- the trigger falls back to the first town, which did not level up:
	-- "reached level N" would be untrue (the texts' doc 6, aom-text)
	local s = { height = 0, done = 4, unlocked = {}, levels = { ["101"] = 5, ["102"] = 4, ["103"] = 3, ["104"] = 2 } }
	local u = rules.step(s, towns({ 5, 4, 3, 2 }), catalog(), rules.stages())
	T.eq(u.h, 5); T.eq(u.town, nil)
	s = { height = 0, done = 4, unlocked = {} }
	u = rules.step(s, towns({ 5, 4, 3, 2 }), catalog(), rules.stages())
	T.eq(u.h, 5); T.eq(u.town, nil, "the first look knows no rise")
end)

T.test("height never goes down; a lower month changes nothing", function()
	local s = { height = 0, done = 4, unlocked = {} }
	rules.step(s, towns({ 5, 4, 3, 2 }), catalog(), rules.stages())
	T.eq(s.height, 5)
	rules.step(s, towns({ 1, 1, 1, 1 }), catalog(), rules.stages())
	T.eq(s.height, 5)
	-- a forced height (the test event) stays too
	s.height = 7
	rules.step(s, towns({}), catalog(), rules.stages())
	T.eq(s.height, 7)
end)

T.test("pick: the land use with more free slots first, equal by order", function()
	local left = rules.left(select(3, rules.index(catalog())), {}, 2)
	T.eq(rules.keys(left), "beverages,furniture,tinned_food")
	T.eq(rules.pick(left, { COMMERCIAL = 1, INDUSTRIAL = 3 }).key, "furniture")
	T.eq(rules.pick(left, { COMMERCIAL = 3, INDUSTRIAL = 1 }).key, "beverages")
	T.eq(rules.pick(left, { COMMERCIAL = 0, INDUSTRIAL = 0 }).key, "beverages")
	T.eq(rules.pick({}, {}), nil)
end)

T.test("nextUnlock: the first height after done with cargo left; soon when reached", function()
	local _, _, targets = rules.index(catalog("tropic"))
	local n = rules.nextUnlock(targets, { furniture = true, tinned_food = true }, 6, 6)
	-- height 7 has nothing in the tropics: 8's tier 3
	T.eq(n.h, 8); T.eq(n.soon, false); T.eq(rules.keys(n.entries), "clothes,machines,tools")
	n = rules.nextUnlock(targets, { furniture = true }, 5, 9)
	T.eq(n.h, 6); T.eq(n.soon, true)
	local all = {}
	for _, e in ipairs(targets) do all[e.key] = true end
	T.eq(rules.nextUnlock(targets, all, 12, 12), nil)
end)

------------------------------------------------------------------------
-- slots and the month's needs
------------------------------------------------------------------------

T.test("stages: base's past Lv0; late_level_demands' on top as it adds them at load", function()
	local st = rules.stages()
	T.eq(table.concat(st.COMMERCIAL, ","), "0,5,9")
	T.eq(table.concat(st.INDUSTRIAL, ","), "0,7,11")
	-- temperate's 6 com / 7 ind categories, Lv12 every 2 (late_level_demands_test)
	st = rules.stages({ first = 12, step = 2, last = 0 }, { COMMERCIAL = 6, INDUSTRIAL = 7 }, plan)
	T.eq(table.concat(st.COMMERCIAL, ","), "0,5,9,12,16,20")
	T.eq(table.concat(st.INDUSTRIAL, ","), "0,7,11,14,18,22,24")
	T.eq(rules.slots(st, C, 4), 1); T.eq(rules.slots(st, C, 12), 4); T.eq(rules.slots(st, I, 30), 7)
	T.eq(rules.slots(nil, C, 5), 0)
end)

T.test("trim: vanilla keeps the Lv0 stage only; the rest is told", function()
	local d = { townLevels2CargoInfos = {
		[0] = { { landUseType = "COMMERCIAL" }, { landUseType = "INDUSTRIAL" } },
		[5] = { { landUseType = "COMMERCIAL" } }, [7] = { { landUseType = 2 } },
	} }
	T.eq(rules.trim(d), "5=COM,7=IND")
	T.eq(#d.townLevels2CargoInfos[0], 2)
	T.eq(d.townLevels2CargoInfos[5], nil)
	T.eq(rules.trim({}), nil)
	T.eq(rules.trim(nil), nil)
end)

T.test("plan: a cargo not unlocked comes off; one change set per town", function()
	local t = towns({ 6, 3 }, { { {}, { ID.meat, ID.books }, { ID.planks } }, { {}, { ID.meat }, { ID.planks } } })
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = {} })
	T.eq(cmds["101"].removed[1], ID.books)
	T.eq(#cmds["101"].needs[2], 1)
	T.eq(cmds["102"], nil, "nothing to change")
	-- unlocked: it stays
	cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { books = true } })
	T.eq(cmds["101"], nil)
end)

T.test("plan: the new cargo to every town with a free slot of its land use", function()
	local _, byKey = rules.index(catalog())
	local t = towns({ 9, 5, 6, 4 })
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true }, new = byKey.beverages })
	-- Lv9: two commercial slots past Lv0, Lv5 / Lv6 one, Lv4 none
	T.truthy(has(cmds["101"].needs[2], ID.beverages)); T.truthy(has(cmds["102"].needs[2], ID.beverages))
	T.truthy(has(cmds["103"].needs[2], ID.beverages)); T.eq(cmds["104"], nil)
	-- only one unlocked commercial cargo: the second slot of the Lv9 town stays free
	T.eq(#cmds["101"].needs[2], 2)
	T.eq(#cmds["101"].added, 1)
	-- the industrial slot of Lv7 stays free: no industrial cargo unlocked
	T.eq(#cmds["101"].needs[3], 1)
end)

T.test("plan: no free slot anywhere: the highest town borrows its next one", function()
	local _, byKey = rules.index(catalog())
	local t = towns({ 4, 6, 3 })
	local cmds, borrowed = rules.plan({ towns = t, catalog = catalog(), unlocked = { furniture = true }, new = byKey.furniture })
	T.truthy(has(cmds["102"].needs[3], ID.furniture))
	T.eq(borrowed["102"][1], ID.furniture)
	T.eq(cmds["101"], nil); T.eq(cmds["103"], nil)
	-- the borrowed one counts: the town at Lv7 later has nothing more to fill
	t[2].level = 7
	t[2].needs = cmds["102"].needs
	cmds, borrowed = rules.plan({ towns = t, catalog = catalog(), unlocked = { furniture = true } })
	T.eq(cmds["102"], nil); T.eq(next(borrowed), nil)
end)

T.test("plan: free slots take the unlocked cargo the fewest towns demand", function()
	local t = towns({ 5, 5, 5 }, {
		{ {}, { ID.meat, ID.beverages }, { ID.planks } },
		{ {}, { ID.meat }, { ID.planks } },
		{ {}, { ID.meat }, { ID.planks } },
	})
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true, tinned_food = true } })
	T.truthy(has(cmds["102"].needs[2], ID.tinned_food))
	T.truthy(has(cmds["103"].needs[2], ID.beverages), "then the one with fewer towns again")
end)

T.test("plan: an empty Lv0 slot is vanilla's (left alone until everything is unlocked)", function()
	local t = towns({ 6 }, { { {}, {}, { ID.planks } } })
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true } })
	-- borrowing still gives the unlocked cargo a demand
	T.truthy(has(cmds["101"].needs[2], ID.beverages))
	-- all unlocked: the start's cargo fills free slots too
	local all = {}
	for k in pairs(CARGO) do all[k] = true end
	t = towns({ 12 }, { { {}, { ID.meat }, { ID.planks } } })
	local st = rules.stages({ first = 12, step = 2, last = 0 }, { COMMERCIAL = 6, INDUSTRIAL = 7 }, plan)
	cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = all, done = true, stages = st })
	-- Lv12: 4 commercial slots, the unlocked cargo before the start's; the
	-- one left over with no town borrows (5)
	T.eq(#cmds["101"].needs[2], 5)
	T.eq(has(cmds["101"].needs[2], ID.fish), false)
	-- not all unlocked: the start's cargo stays out of the slots
	cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true }, done = false, stages = st })
	T.eq(#cmds["101"].needs[2], 2)
end)

T.test("plan: strawberries' demand rides in the same command; skipped towns get none", function()
	local t = towns({ 5, 5 })
	local edits = { ["101"] = { c = 99, add = true }, ["102"] = { c = 98, add = false } }
	t[2].needs[2][#t[2].needs[2] + 1] = 98
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true }, edits = edits })
	T.truthy(has(cmds["101"].needs[2], 99))
	-- strawberries take 101's Lv5 slot; 102's is free once 98 is off
	T.truthy(has(cmds["102"].needs[2], ID.beverages))
	T.eq(has(cmds["102"].needs[2], 98), false)
	-- 102 skipped (had its command this month): no change for it
	cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = {}, edits = edits, skip = { ["102"] = true } })
	T.eq(cmds["102"], nil)
	T.truthy(has(cmds["101"].needs[2], 99))
end)

T.test("plan: strawberries count as a commercial slot", function()
	local t = towns({ 5 }, { { {}, { ID.meat, 99 }, { ID.planks } } })
	local cmds = rules.plan({ towns = t, catalog = catalog(), unlocked = { beverages = true, tinned_food = true } })
	-- beverages and tinned food: one of them via borrowing, none into the slot
	T.eq(cmds["101"] ~= nil, true)
	T.eq(#cmds["101"].needs[2], 4, "the slot is the strawberries'; the two unlocked cargo with no town borrow")
end)

T.test("plan and step: nil, empty and odd input", function()
	T.eq(next((rules.plan({}))), nil)
	T.eq(next((rules.plan({ towns = {}, catalog = {} }))), nil)
	local s = {}
	T.eq(rules.step(s, nil, nil, nil), nil)
	T.eq(s.height, 0); T.eq(s.done, rules.FIRST - 1)
	-- a town without needs
	local cmds = rules.plan({ towns = { { id = 1, level = 5 } }, catalog = catalog(), unlocked = {} })
	T.eq(next(cmds), nil)
	-- all unlocked, Lv12 with everything demanded: nothing to add
	T.eq(rules.allDone({}, {}, 4), true)
	T.eq(rules.tierOf("tools", nil), 3)
	T.eq(rules.tierOf("odd", "::/cargos/vehicles/vehicles.cargo"), 4)
	T.eq(rules.tierOf(nil, nil), nil)
end)

T.test("config version: the numbers pinned to CONFIG_VERSION (bump it with them)", function()
	T.eq(rules.CONFIG_VERSION, 1)
	T.eq(rules.configText(), "share 0.8 max 8; 5=5,4,3,2,1,1,1,1; 6=6,5,4,3,2,1,1,1; 7=7,6,5,4,3,2,1,1; 8=8,7,6,5,4,3,2,1; "
		.. "9=9,8,7,6,5,4,3,2; 10=10,9,8,7,6,5,5,4; 11=11,10,9,8,8,7,6,5; 12=12,11,10,10,9,8,7,6; "
		.. "tier 5=2,6=2,7=2,8=3,9=3,10=3,11=3,12=4")
end)

T.test("expFor: base's level costs (1000, x1.5), the level formula reads it back; bad input", function()
	T.eq(rules.expFor(1, 1000, 1.5), 0); T.eq(rules.expFor(0, 1000, 1.5), 0)
	T.eq(rules.expFor(2, 1000, 1.5), 1000)
	T.eq(rules.expFor(3, 1000, 1.5), 2500)
	T.eq(rules.expFor(5, 1000, 1.5), 8125)
	-- base town_cargo_util.getLevelAndFraction, copied: the level of exp
	local function levelOf(exp, b, s)
		if exp < b then return 1 end
		return math.floor(math.log(1 - ((exp + 1) * (1 - s) / b)) / math.log(s)) + 1
	end
	for L = 2, 20 do
		local e = rules.expFor(L, 1000, 1.5)
		T.eq(levelOf(e + 1, 1000, 1.5), L, "Lv" .. L)
		T.eq(levelOf(e - 2, 1000, 1.5), L - 1, "just short of Lv" .. L)
	end
	T.eq(rules.expFor(5, nil, 1.5), nil); T.eq(rules.expFor(5, 1000, 1), nil); T.eq(rules.expFor(nil, 1000, 1.5), nil)
	T.eq(rules.expFor(5, 0, 1.5), nil)
end)
