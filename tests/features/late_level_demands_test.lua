-- late_level_demands: the loadEconomy modifier adds demand stages past
-- Lv11, commercial and industrial taking turns, no more per land use than
-- the economy has cargo categories for
local T = ...

local f = T.feature("late_level_demands")
local plan = require "hummer_age_of_mobility::/features/late_level_demands/plan.lua"

local FILE = "economy/temperate.eco.lua"

-- base 40444 placementparamsutil.getDefaultTownLevels2CargoInfos
local function baseLevels()
	return {
		[0] = {
			{ landUseType = "COMMERCIAL", maxTier = 1 },
			{ landUseType = "INDUSTRIAL", minTier = 0, maxTier = 1 },
		},
		[5] = { { landUseType = "COMMERCIAL", minTier = 0, maxTier = 1 } },
		[7] = { { landUseType = "INDUSTRIAL", minTier = 0, maxTier = 1 } },
		[9] = { { landUseType = "COMMERCIAL", minTier = 0, maxTier = 2 } },
		[11] = { { landUseType = "INDUSTRIAL", minTier = 0, maxTier = 2 } },
	}
end

-- cargo categories: com/ind = number of each land use. Counts per climate,
-- from the base 40444 .eco.lua files run through placementparamsutil
-- (2026-11-15): temperate 6/7, subarctic 6/7, dry 5/7, tropic 5/6, all 7/8
local function categories(com, ind)
	local c = {}
	for i = 1, com do c["com" .. i] = { tier = i % 3, landUses = { "COMMERCIAL" } } end
	for i = 1, ind do c["ind" .. i] = { tier = i % 3, landUses = { "INDUSTRIAL" } } end
	-- raw cargo, demanded by no town
	c.coal = { tier = 0 }
	return c
end

local function economy(com, ind)
	return { cargoCategories = categories(com or 6, ind or 7), townLevels2CargoInfos = baseLevels() }
end

local function run(data, raw)
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, raw or {}), addModifier)
	return w.applyModifiers("loadEconomy", FILE, data), w
end

local function sortedLevels(levels)
	local out = {}
	for k in pairs(levels) do out[#out + 1] = k end
	table.sort(out)
	return table.concat(out, ",")
end

local function landUses(levels, from)
	local out = {}
	local ks = {}
	for k in pairs(levels) do if k >= from then ks[#ks + 1] = k end end
	table.sort(ks)
	for _, k in ipairs(ks) do out[#out + 1] = levels[k][1].landUseType:sub(1, 1) end
	return table.concat(out)
end

T.test("options: on by default, first Lv12, every 2 levels", function()
	local o = T.options({ f }, {}).late_level_demands
	T.eq(o.enabled, true)
	T.eq(o.first, 12)
	T.eq(o.step, 2)
end)

T.test("temperate: 3 com + 4 ind stages, Lv12..24, alternating com first", function()
	local d, w = run(economy(6, 7))
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11,12,14,16,18,20,22,24")
	-- commercial runs out after 20, so 24 is industrial too
	T.eq(landUses(d.townLevels2CargoInfos, 12), "CICICII")
	local e = d.townLevels2CargoInfos[12][1]
	T.eq(e.minTier, 0); T.eq(e.maxTier, 2)
	T.eq(#d.townLevels2CargoInfos[12], 1)
	T.eq(w.logsWith("levels 12=COM,14=IND,16=COM,18=IND,20=COM,22=IND,24=IND"), 1)
end)

T.test("cap per climate: subarctic 6/7, dry 5/7, tropic 5/6, all 7/8", function()
	T.eq(landUses(run(economy(6, 7)).townLevels2CargoInfos, 12), "CICICII")
	T.eq(landUses(run(economy(5, 7)).townLevels2CargoInfos, 12), "CICIII")
	T.eq(landUses(run(economy(5, 6)).townLevels2CargoInfos, 12), "CICII")
	local d = run(economy(7, 8))
	T.eq(landUses(d.townLevels2CargoInfos, 12), "CICICICII")
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11,12,14,16,18,20,22,24,26,28")
end)

T.test("no candidates left: nothing added", function()
	local d = run(economy(3, 3))
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11")
	-- fewer categories than base stages: no negative count, nothing added
	T.eq(sortedLevels(run(economy(1, 0)).townLevels2CargoInfos), "0,5,7,9,11")
end)

T.test("existing stages kept as they were", function()
	local d = run(economy())
	local l = d.townLevels2CargoInfos
	T.eq(#l[0], 2)
	T.eq(l[0][1].landUseType, "COMMERCIAL"); T.eq(l[0][1].maxTier, 1); T.eq(l[0][1].minTier, nil)
	T.eq(l[0][2].landUseType, "INDUSTRIAL")
	T.eq(l[5][1].maxTier, 1); T.eq(l[9][1].maxTier, 2)
	T.eq(l[11][1].landUseType, "INDUSTRIAL")
	T.eq(d.cargoCategories.coal.tier, 0)
end)

T.test("a level another mod already uses is skipped and counted", function()
	local data = economy(6, 7)
	data.townLevels2CargoInfos[14] = { { landUseType = "COMMERCIAL", minTier = 1, maxTier = 1 } }
	local l = run(data).townLevels2CargoInfos
	T.eq(l[14][1].minTier, 1); T.eq(#l[14], 1)
	-- com left 2 (one taken by level 14), ind 4: 12 C, (14 kept), 16 I, 18 C, 20 I, 22 I, 24 I
	T.eq(sortedLevels(l), "0,5,7,9,11,12,14,16,18,20,22,24")
	T.eq(landUses(l, 12), "CCICIII")
end)

T.test("settings: first level and interval", function()
	local l = run(economy(6, 7), { late_level_demands__first = 3, late_level_demands__step = 1 }).townLevels2CargoInfos
	T.eq(sortedLevels(l), "0,5,7,9,11,14,15,16,17,18,19,20")
	T.eq(landUses(l, 14), "CICICII")
	l = run(economy(6, 7), { late_level_demands__step = 3 }).townLevels2CargoInfos
	T.eq(sortedLevels(l), "0,5,7,9,11,12,15,18,21,24,27,30")
end)

T.test("numeric land use types and duplicate land uses counted once", function()
	local data = {
		cargoCategories = {
			a = { landUses = { 1, "COMMERCIAL" } },
			b = { landUses = { "commercial" } },
			c = { landUses = { 2 } },
		},
		townLevels2CargoInfos = { [0] = { { landUseType = 1 }, { landUseType = 2 } } },
	}
	local l = run(data).townLevels2CargoInfos
	-- com 2 - 1 = 1, ind 1 - 1 = 0
	T.eq(sortedLevels(l), "0,12")
	T.eq(l[12][1].landUseType, "COMMERCIAL")
end)

T.test("data nil, empty, no levels, no categories: passed on, no error", function()
	local _, w = run(nil)
	T.eq(w.logsWith("modifier failed"), 0)
	local d, w2 = run({})
	T.eq(next(d), nil)
	T.eq(w2.logsWith("no townLevels2CargoInfos"), 1)
	T.eq(w2.logsWith("modifier failed"), 0)
	local d3, w3 = run({ townLevels2CargoInfos = baseLevels() })
	T.eq(sortedLevels(d3.townLevels2CargoInfos), "0,5,7,9,11")
	T.eq(w3.logsWith("no cargoCategories"), 1)
	local d4 = run({ cargoCategories = {}, townLevels2CargoInfos = {} })
	T.eq(next(d4.townLevels2CargoInfos), nil)
	-- empty levels table with candidates: all of them become stages
	local d5 = run({ cargoCategories = categories(1, 1), townLevels2CargoInfos = {} })
	T.eq(sortedLevels(d5.townLevels2CargoInfos), "12,14")
end)

T.test("odd entries in the economy are ignored", function()
	local data = economy(6, 7)
	data.cargoCategories.bad = "x"
	data.cargoCategories.bad2 = { landUses = "COMMERCIAL" }
	data.townLevels2CargoInfos[3] = "x"
	data.townLevels2CargoInfos[4] = { "x", { landUseType = {} } }
	T.eq(landUses(run(data).townLevels2CargoInfos, 12), "CICICII")
end)

T.test("plan.apply: bad step falls back to at least 1", function()
	local data = economy(6, 7)
	local added = plan.apply(data, 12, 0)
	T.eq(#added, 7)
	T.eq(added[7].level, 18)
end)

T.test("last: default is until exhausted (same as before)", function()
	T.eq(T.options({ f }, {}).late_level_demands.last, 0)
	T.eq(sortedLevels(run(economy(6, 7)).townLevels2CargoInfos), "0,5,7,9,11,12,14,16,18,20,22,24")
end)

T.test("last Lv16: nothing added above 16", function()
	local d, w = run(economy(6, 7), { late_level_demands__last = 2 })
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11,12,14,16")
	T.eq(landUses(d.townLevels2CargoInfos, 12), "CIC")
	T.eq(w.logsWith("levels 12=COM,14=IND,16=COM (left com 1, ind 3)"), 1)
	d = run(economy(6, 7), { late_level_demands__last = 3, late_level_demands__step = 1 })
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11,12,13,14,15,16,17,18")
end)

T.test("last below first: nothing added, no error", function()
	-- first Lv16 is the highest choice, so use plan directly for a lower last
	local data = economy(6, 7)
	local added = plan.apply(data, 16, 2, 14)
	T.eq(#added, 0)
	T.eq(sortedLevels(data.townLevels2CargoInfos), "0,5,7,9,11")
	-- last equal to first: exactly one stage
	data = economy(6, 7)
	T.eq(#plan.apply(data, 16, 2, 16), 1)
	local d = run(economy(6, 7), { late_level_demands__first = 4, late_level_demands__last = 2 })
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11,16")
end)

T.test("plan.apply: last nil/0/bad means no limit", function()
	for _, v in ipairs({ 0, "x", -1 }) do
		T.eq(#plan.apply(economy(6, 7), 12, 2, v), 7)
	end
	T.eq(#plan.apply(economy(6, 7), 12, 2), 7)
end)

T.test("switched off: economy not changed", function()
	local d = run(economy(), { late_level_demands = 1 })
	T.eq(sortedLevels(d.townLevels2CargoInfos), "0,5,7,9,11")
end)

T.test("only loadEconomy is hooked, no game script or GUI", function()
	local kinds = {}
	for k in pairs(f.modifiers) do kinds[#kinds + 1] = k end
	T.eq(table.concat(kinds, ","), "loadEconomy")
	T.eq(f.gameScript, nil)
	T.eq(f.gui, nil)
	T.eq(f.postRunFn, nil)
end)
