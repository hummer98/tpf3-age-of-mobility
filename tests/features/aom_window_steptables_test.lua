-- The AoM window's levels tables by group (D-20261120-26, U9): pollution
-- control's two cargo tables (processing, raw) and the boost's four
-- processing groups, each under its small heading (a boost group's
-- industries named from the game), each level's cargo of that group and
-- its name for it, the note of a cargo's other candidates on the level
-- that first asks it, and the tables of a reader without the groups.
local T = ...

local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
-- the note of a chosen cargo's other candidates (tabs.UI step_alt): the
-- first, then each further one "if that is not made either"
local function altNote(first, rest, lang)
	lang = lang or "ja"
	return (tabs.UI.step_alt[lang]:gsub("{1}", function() return first end):gsub("{2}", function() return table.concat(rest, tabs.UI.step_alt_then[lang]) end))
end
local wui = require "hummer_age_of_mobility::/features/aom_window/ui.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local psxModel = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local groups = require "hummer_age_of_mobility::/features/industry_upgrades/groups.lua"

local function short(c) return tostring(c):match("([^/]+)%.cargo$") or tostring(c) end
local function US() return { pollution = pollution.STEPS, boost = boost.STEPS, tables = pollution.TABLES, materials = boost.MATERIALS,
	material = boost.MATERIAL, industries = groups.INDUSTRIES } end
local function input(extra)
	local i = { lang = "ja", upgradeSteps = US(),
		cargoInfo = function(c) local n = short(c); return { name = "名:" .. n, icon = "ui/" .. n .. ".tga" } end,
		industryName = function(stem) return "工:" .. stem end }
	for k, v in pairs(extra or {}) do i[k] = v end
	return i
end
local function ui(lang)
	return function(k) local t = tabs.UI[k]; return t and (t[lang or "ja"] or t.en) or ("<" .. k .. ">") end
end
local function names(chips)
	local out = {}
	for i, c in ipairs(chips or {}) do out[i] = c.name end
	return table.concat(out, ",")
end
local function stems(g)
	local out = {}
	for stem, grp in pairs(groups.INDUSTRIES) do if grp == g then out[#out + 1] = stem end end
	table.sort(out)
	return out
end

T.test("tables by group: pollution control's processing and raw tables, the boost's A to D, each with its heading", function()
	local pt = view.stepTables(input(), ui(), "pollution")
	T.eq(#pt, 2)
	T.eq(pt[1].table.group, "processing"); T.eq(pt[2].table.group, "raw")
	T.eq(pt[1].title, tabs.UI.st_group_processing.ja); T.eq(pt[2].title, tabs.UI.st_group_raw.ja)
	local bt = view.stepTables(input(), ui(), "boost")
	T.eq(#bt, 4)
	for i, g in ipairs({ "A", "B", "C", "D" }) do
		T.eq(bt[i].table.group, g)
		-- the group's industries from the game, in the stems' order
		local want = {}
		for _, s in ipairs(stems(g)) do want[#want + 1] = "工:" .. s end
		T.eq(bt[i].title, view.fill(tabs.UI.st_group_with.ja, tabs.UI["st_group_" .. g:lower()].ja, table.concat(want, "・")))
		T.eq(#bt[i].table.rows, #boost.STEPS)
	end
	-- names the game cannot read are left out; none read: the heading alone
	local some = view.stepTables(input({ industryName = function(stem) return stem == "saw_mill" and "製材所" or nil end }), ui(), "boost")
	T.eq(some[3].title, "木工の工場（製材所）")
	T.eq(some[1].title, tabs.UI.st_group_a.ja)
	T.eq(view.stepTables(input({ industryName = false }), ui(), "boost")[2].title, tabs.UI.st_group_b.ja)
	-- English
	local en = view.stepTables(input({ lang = "en", industryName = function() return nil end }), ui("en"), "boost")
	T.eq(en[1].title, "Furnace works")
end)

T.test("pollution control by table: each slot's first candidate from its step, the candidates' note on the step that adds it, raw names", function()
	for gi, g in ipairs({ "processing", "raw" }) do
		local st = view.stepTables(input(), ui(), "pollution")[gi].table
		local slots = pollution.TABLES[g]
		for i, s in ipairs(pollution.STEPS) do
			local r = st.rows[i]
			local want, newSlot = {}, nil
			for k, slot in ipairs(slots) do
				if slot.from <= i then want[#want + 1] = "名:" .. short(slot.candidates[1]) end
				if slot.from == i then newSlot = k end
			end
			T.eq(names(r.chips), table.concat(want, ","), g .. " " .. i)
			if newSlot then
				local c = slots[newSlot].candidates
				-- an earlier slot's chip left out of the note (select's taken)
				local earlier = {}
				for k = 1, newSlot - 1 do earlier[slots[k].candidates[1]] = true end
				local rest = {}
				for j = 2, #c do if not earlier[c[j]] then rest[#rest + 1] = "名:" .. short(c[j]) end end
				T.eq(r.alt, altNote("名:" .. short(c[1]), rest), g .. " " .. i)
			else
				T.eq(r.alt, nil, g .. " " .. i .. ": no slot added")
			end
			T.eq(r.tech, g == "raw" and s.rawName.ja or s.name.ja)
			T.eq(r.effect, string.format("-%d%%", math.floor((1 - s.f) * 100 + 0.5)))
		end
	end
	-- the raw table's first slot as decided (clay first, D-20261120-26's
	-- reorder to what the maps make from the start; rubber leads the fourth)
	local raw = view.stepTables(input(), ui(), "pollution")[2].table
	T.eq(raw.rows[1].chips[1].name, "名:clay"); T.eq(raw.rows[7].chips[4].name, "名:rubber")
end)

T.test("the boost by group: each level's cargo of the group, the building material's candidates once, A's names", function()
	local bt = view.stepTables(input(), ui(), "boost")
	local A, B, C, D = bt[1].table, bt[2].table, bt[3].table, bt[4].table
	-- A and C: a building material (its first candidate as the chip), coal
	-- from level 3, fuel, tools and machines from 5, vehicles at 7
	for _, t in ipairs({ A, C }) do
		T.eq(names(t.rows[1].chips), "名:bricks"); T.eq(names(t.rows[2].chips), "名:bricks")
		T.eq(names(t.rows[3].chips), "名:bricks,名:coal"); T.eq(names(t.rows[4].chips), "名:bricks,名:coal")
		T.eq(names(t.rows[5].chips), "名:fuel,名:tools,名:machines"); T.eq(names(t.rows[7].chips), "名:fuel,名:tools,名:machines,名:vehicles")
		T.eq(t.rows[1].alt, altNote("名:bricks", { "名:cement", "名:planks", "名:sand", "名:chemicals" }))
		for i = 2, 7 do T.eq(t.rows[i].alt, nil, "once, on the first level") end
	end
	T.eq(names(B.rows[1].chips), "名:planks"); T.eq(names(B.rows[3].chips), "名:planks,名:coal"); T.eq(B.rows[1].alt, nil)
	T.eq(names(D.rows[1].chips), "名:chemicals"); T.eq(names(D.rows[5].chips), "名:fuel,名:chemicals,名:glass")
	T.eq(names(D.rows[7].chips), "名:fuel,名:chemicals,名:glass,名:dyes")
	-- A's names where it has its own, the plain ones elsewhere and in B to D
	for i, s in ipairs(boost.STEPS) do
		T.eq(A.rows[i].tech, s.aName and s.aName.ja or s.name.ja, "A " .. i)
		for _, t in ipairs({ B, C, D }) do T.eq(t.rows[i].tech, s.name.ja) end
		T.eq(A.rows[i].effect, string.format("+%d%%", math.floor(s.boost * 100 + 0.5)))
		T.eq(A.rows[i].year, tostring(s.year))
	end
	-- a candidate the game cannot read (not in this climate) left out of the note
	local noCement = input({ cargoInfo = function(c) local n = short(c); if n == "cement" then return nil end; return { name = "名:" .. n } end })
	T.eq(view.stepTables(noCement, ui(), "boost")[1].table.rows[1].alt, altNote("名:bricks", { "名:planks", "名:sand", "名:chemicals" }))
	-- the first candidate not of this map's climate (bricks on a subarctic
	-- map): the chip is the first the game reads, the note the rest
	local noBricks = input({ cargoInfo = function(c) local n = short(c); if n == "bricks" then return nil end; return { name = "名:" .. n } end })
	local nb = view.stepTables(noBricks, ui(), "boost")[1].table
	T.eq(names(nb.rows[1].chips), "名:cement"); T.eq(names(nb.rows[3].chips), "名:cement,名:coal")
	T.eq(nb.rows[1].alt, altNote("名:cement", { "名:planks", "名:sand", "名:chemicals" }))
	-- pollution control's raw fourth slot (rubber, the tropics') the same way
	local noRubber = input({ cargoInfo = function(c) local n = short(c); if n == "rubber" then return nil end; return { name = "名:" .. n } end })
	local raw = view.stepTables(noRubber, ui(), "pollution")[2].table
	T.eq(raw.rows[7].chips[4].name, "名:plastic"); T.eq(raw.rows[7].alt, altNote("名:plastic", { "名:fabric" }))
	-- English: the run-time keys, A's own
	local en = view.stepTables(input({ lang = "en" }), ui("en"), "boost")[1].table
	T.eq(en.rows[1].tech, boost.STEPS[1].aName.en)
	T.eq(en.rows[1].alt, "(if nothing makes 名:bricks: 名:cement → 名:planks → 名:sand → 名:chemicals)")
end)

T.test("without the groups' data (an older reader, odd input): one table of the steps' own cargo, no heading; nothing raises", function()
	local bare = view.stepTables({ lang = "ja", upgradeSteps = { pollution = pollution.STEPS, boost = boost.STEPS } }, ui(), "pollution")
	T.eq(#bare, 1); T.eq(bare[1].title, nil); T.eq(bare[1].table.group, nil)
	T.eq(bare[1].table.rows[1].chips[1].name, short(pollution.STEPS[1].cargo[1]))
	local bb = view.stepTables({ lang = "ja", upgradeSteps = { pollution = pollution.STEPS, boost = boost.STEPS } }, ui(), "boost")
	T.eq(#bb, 1); T.eq(bb[1].table.rows[1].chips[1].name, "planks", "B's flat list")
	for _, i in ipairs({ {}, { upgradeSteps = false }, { upgradeSteps = { tables = {} } }, { upgradeSteps = { boost = {} , materials = {} } } }) do
		T.eq(#view.stepTables(i, ui(), "pollution"), 0)
		T.eq(#view.stepTables(i, ui(), "boost"), 0)
	end
	-- odd tables: an empty group, a slot without candidates, a step without groups
	local odd = input({ upgradeSteps = { pollution = pollution.STEPS, boost = { { key = "x", year = 1900, boost = 0.25, name = { ja = "x", en = "x" } } },
		tables = { processing = { { from = 1 } }, raw = {} }, materials = {}, material = boost.MATERIAL } })
	local p = view.stepTables(odd, ui(), "pollution")
	T.eq(#p, 2); T.eq(#p[1].table.rows[1].chips, 0); T.eq(#p[2].table.rows[1].chips, 0)
	local b = view.stepTables(odd, ui(), "boost")
	T.eq(#b, 4); T.eq(#b[1].table.rows[1].chips, 0); T.eq(b[1].table.rows[1].effect, "+25%")
	-- an unknown kind: nothing
	T.eq(#view.stepTables(input(), ui(), "storage"), 0)
end)

local function tr(_, _, fallback, lang) return type(fallback) == "table" and (fallback[lang or "ja"] or fallback.en) or tostring(fallback) end
local function snapInput(extra)
	local i = input({
		tr = function(id, key, fb) return tr(id, key, fb, "ja") end,
		isOn = function() return true end,
		featureName = function(id) return { ja = "名前:" .. id, en = "name:" .. id } end,
		year = 1923, models = { speed = psxModel }, texts = texts, region = region,
	})
	for k, v in pairs(extra or {}) do i[k] = v end
	return i
end

T.test("the pollution tab: each table under its heading, one note per kind after its tables, all under the group's fold", function()
	local snap = view.snapshot(snapInput())
	local tab
	for _, t in ipairs(snap.tabs) do if t.key == "pollution" then tab = t end end
	local seq = {}
	for i, b in ipairs(tab.blocks) do
		if b.kind == "steptable" then
			T.eq(tab.blocks[i - 1].kind, "sub", "a heading right above")
			T.truthy(b.under, "under the fold")
			T.eq(tab.blocks[i - 1].under, b.under, "the heading under the same fold")
			seq[#seq + 1] = b.group
		elseif b.kind == "note" and (b.text == tabs.UI.step_note_pollution.ja or b.text == tabs.UI.step_note_boost.ja) then
			seq[#seq + 1] = b.text == tabs.UI.step_note_pollution.ja and "note:pollution" or "note:boost"
			T.eq(tab.blocks[i - 1].kind, "steptable")
		end
	end
	T.eq(table.concat(seq, ","), "processing,raw,note:pollution,A,B,C,D,note:boost")
	-- drawn: a heading is the light-blue small heading, every table's rows there
	local B = T.mock.builtin()
	local open = {}
	for gi = 1, 12 do open[view.groupKey("pollution", gi)] = true end
	local root = wui.content(B.b, snap, { tab = "pollution", open = open }, {})
	T.eq(#B.outside(root), 0, "every node in the tree")
	local subs, blue = 0, 0
	local function walk(t)
		if type(t) ~= "table" then return end
		-- (the boost's rule row of the same words is a rule's condition)
		local cls = type(t) == "table" and type(t.meta) == "table" and tostring(t.meta.class) or ""
		if t.w == "TextView" and t.text == tabs.UI.st_group_raw.ja and cls:find("aom-st-group", 1, true) then subs = subs + 1 end
		if t.w == "TextView" and t.text == tabs.UI.st_group_raw.ja and cls:find("aom-subtitle", 1, true) then blue = blue + 1 end
		for _, v in pairs(t) do if type(v) == "table" then walk(v) end end
	end
	walk(B.tree(root))
	T.eq(subs, 1)
	T.eq(blue, 0, "a table's heading is not the fold's light blue")
	-- the boost's rows in U6's words: the cargo row is the processing
	-- industries', the raw ones have rows of their own (workers and food)
	local rt, rs = {}, {}
	for _, b in ipairs(tab.blocks) do if b.kind == "rule" then rt[#rt + 1] = b.cond; rs[#rs + 1] = tostring(b.res) end end
	local all = table.concat(rt, "\n")
	T.truthy(all:find("加工産業の増産", 1, true), all)
	T.truthy(all:find("増産と公害", 1, true))
	T.truthy(all:find("原料産業の労働者の定員", 1, true), all)
	local res = table.concat(rs, "\n")
	T.truthy(res:find("労働者の定員が増え", 1, true), res)
	T.truthy(res:find("30・40・50・60・80・100・150人", 1, true), res)
	T.eq(res:find("食品・繊維・紙の工場」と同じ品目", 1, true), nil, "the bridge's row replaced")
	-- each row in its own table: the processing industries' row is the boost's,
	-- pollution control's first row is every industry's
	local byTable = {}
	local function walkT(t, seen)
		if type(t) ~= "table" or seen[t] then return end
		seen[t] = true
		if type(t.steps) == "string" and type(t.rows) == "table" then
			local conds = {}
			for _, r in ipairs(t.rows) do conds[#conds + 1] = type(r.cond) == "table" and r.cond.ja or "" end
			byTable[t.steps] = table.concat(conds, "\n")
		end
		for _, v in pairs(t) do walkT(v, seen) end
	end
	walkT(tabs, {})
	T.truthy(byTable.boost and byTable.boost:find("加工産業の増産", 1, true), tostring(byTable.boost))
	T.truthy(byTable.boost:find("原料産業の労働者の定員", 1, true))
	T.truthy(byTable.pollution and byTable.pollution:find("^公害対策の効き目"), tostring(byTable.pollution))
	T.eq(byTable.pollution:find("加工産業", 1, true), nil)
	T.truthy(all:find("\n原料産業の増産\n", 1, true), all)
	T.eq(all:find("原料産業がもともと持つバニラのブースター", 1, true), nil, "the row of before replaced")
end)

T.test("aom-ui's review: pollution control's L5 note never offers clay, which the same row already asks (select passes over an earlier slot's cargo)", function()
	-- the choice itself: slot 1 took clay, slot 3 with no plastic made goes
	-- on past clay to rubber
	local made = function(c) return short(c) ~= "plastic" end
	local list = pollution.select(groups.A or "A", 5, { made = made })
	T.eq(list[1], "clay"); T.eq(list[3], "rubber", table.concat(list, ","))
	-- the table's note on L5 of the processing table: no clay
	local st = view.stepTables(input(), ui(), "pollution")[1].table
	local alt = st.rows[5].alt
	T.truthy(alt and alt:find("名:plastic", 1, true), tostring(alt))
	T.eq(alt:find("名:clay", 1, true), nil, alt)
	T.truthy(alt:find("名:rubber", 1, true), alt)
	-- what is left out is the earlier slot's chip as the map reads it: a
	-- climate without clay shows stone first, so stone leaves the later
	-- note and clay stays out as unread (tables of the test's own)
	local function us2()
		local u = US()
		u.tables = { processing = {
			{ from = 1, candidates = { pollution.cargo("clay"), pollution.cargo("stone"), pollution.cargo("logs") } },
			{ from = 3, candidates = { pollution.cargo("glass"), pollution.cargo("stone"), pollution.cargo("clay"), pollution.cargo("sand") } } }, raw = {} }
		return u
	end
	local function alt3(info) return view.stepTables(input({ upgradeSteps = us2(), cargoInfo = info }), ui(), "pollution")[1].table.rows[3].alt end
	T.eq(alt3(nil), altNote("名:glass", { "名:stone", "名:sand" }))
	local noClay = function(c) local n = short(c); if n == "clay" then return nil end return { name = "名:" .. n } end
	T.eq(alt3(noClay), altNote("名:glass", { "名:sand" }))
	-- the first slot's own note keeps every other candidate
	T.truthy(st.rows[1].alt:find("名:stone", 1, true))
	-- the boost's material note: no cargo of the same row's other chips
	-- (its group's other cargo is no building material)
	for _, x in ipairs(view.stepTables(input(), ui(), "boost")) do
		for _, r in ipairs(x.table.rows) do
			if r.alt then
				for ci = 2, #r.chips do
					local nm = r.chips[ci].name
					T.eq(r.alt:find(nm, 1, true), nil, nm .. " in " .. r.alt)
				end
			end
		end
	end
end)

T.test("aom-ui's review: a levels table's heading white with more room above, the fold's title and other subtitles keep the light blue", function()
	-- the window's rules as window.css.lua adds them
	local env = setmetatable({}, { __index = _G })
	local css = {}
	env.require = function(name)
		if name == "::/gui/main/stylesheetutil.lua" then
			return { makeAdder = function() return function(sel, props) css[sel] = props end end }
		end
		return require(name)
	end
	assert(loadfile(T.root .. "/content/features/aom_window/window.css.lua", "t", env))()
	env.data()
	local grp = css["Window!aom-window TextView!aom-st-group"]
	T.truthy(grp)
	T.eq(grp.color, nil, "white: base's body text")
	T.truthy(grp.margin[1] >= 18 and grp.margin[1] <= 20, tostring(grp.margin[1]))
	-- wider above than the gap between two rows' text inside the table
	local lv = css["Window!aom-window TextView!aom-st-level"].margin
	T.truthy(grp.margin[1] > lv[1] + lv[3])
	T.eq(grp.size[1], css["Window!aom-window TextView!aom-subtitle"].size[1], "wraps as the subtitle did")
	-- unchanged: the fold's title and the other small headings
	T.eq(css["Window!aom-window TextView!aom-group-title"].color[1], 0.85)
	T.eq(css["Window!aom-window TextView!aom-subtitle"].color[1], 0.85)
	T.eq(css["Window!aom-window TextView!aom-subtitle"].margin[1], 12)
	-- only the levels tables' headings take it: another tab's "sub" stays
	local snap = view.snapshot(snapInput())
	local steps, others = 0, 0
	for _, tab in ipairs(snap.tabs or {}) do
		for _, b in ipairs(tab.blocks or {}) do
			if b.kind == "sub" and b.steps then steps = steps + 1 elseif b.kind == "sub" then others = others + 1 end
		end
	end
	T.eq(steps, 6, "pollution control's two tables and the boost's four")
	T.truthy(others > 0)
end)

-- D-20261215-01: the levels table follows pollution.STEPS (f and year) by
-- itself; the numbers the player sees, written out
T.test("D-20261215-01: pollution control's table shows -30% to -97% and level 1 from 1910, level 2 from 1930", function()
	for gi = 1, 2 do
		local st = view.stepTables(input(), ui(), "pollution")[gi].table
		local eff, yrs = {}, {}
		for i, r in ipairs(st.rows) do eff[i], yrs[i] = r.effect, r.year end
		T.eq(table.concat(eff, ","), "-30%,-40%,-60%,-64%,-82%,-88%,-97%", "table " .. gi)
		T.eq(table.concat(yrs, ","), "1910,1930,1950,1970,1990,2010,2030", "table " .. gi)
	end
end)
