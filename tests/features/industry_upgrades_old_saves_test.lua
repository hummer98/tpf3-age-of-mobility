-- industry_upgrades and saves of before D-20261120-26 (U8): an industry
-- whose upgrades were built before the groups (its stocks the cargo of
-- the key of before, no keys of choice.lua) is shown as it runs, with
-- what its next rebuild takes; what a level up newly asks of the map is
-- judged against the stocks it was built with; the earlier years of the
-- boost's levels only let the trade volume start sooner; the boosters of
-- the three levels of before stay what they were. Also the boost's level
-- up naming the cargo it no longer takes (U9: the fifth level replaces
-- every cargo of the fourth).
local T = ...

local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local choice = require "hummer_age_of_mobility::/features/industry_upgrades/choice.lua"
local view = require "hummer_age_of_mobility::/features/industry_upgrades/view.lua"

local H = dofile(T.root .. "/tests/features/industry_upgrades/game_world.lua")(T)
local C = pollution.cargo
local ALL = { "emission_factors", "industry_upgrades" }
local MODULES = { "hummer_age_of_mobility::/features/industry_upgrades/world.lua" }

local function readAll(w, ind)
	local s = T.worker(ALL, w, { modules = MODULES })
	return s.guiHandleEvent(nil, w.state, w.guiState, "", "", view.EV_READ, { industry = ind })
end
local function applyKind(w, c, kind, step)
	T.worker(ALL, w).handleEvent(nil, w.state, "", "hummer_age_of_mobility", view.EV_APPLY, { construction = c, kind = kind, step = step })
end
local function setBank(w, con, years)
	w.state.data = w.state.data or { core = {}, f = {}, v = {} }
	local sl = w.state.data.f.industry_upgrades or { emissionFactors = {}, known = {}, jobs = {} }
	sl.bank = sl.bank or {}
	sl.bank[tostring(con)] = { years = years, seed = con * 10 }
	w.state.data.f.industry_upgrades = sl
	w.state.data.v.industry_upgrades = 1
end
local function slice(w) return w.state.data and w.state.data.f.industry_upgrades or nil end
local function cardOf(model, id)
	for _, c in ipairs(model.cards or {}) do if c.id == id then return c end end
	return nil
end
local function blocksOf(model, id, t)
	local out = {}
	for _, part in ipairs((cardOf(model, id) or {}).parts or {}) do
		for _, b in ipairs(part) do if b.t == t then out[#out + 1] = b end end
	end
	return out
end
local function buyItem(model, id, step)
	for _, b in ipairs(blocksOf(model, id, "buy")) do
		for _, it in ipairs(b.items) do if it.button.step == step then return it end end
	end
	return nil
end
local function noteOf(model, id)
	local want = view.STRINGS.renew.en:match("^(.-)%{1%}")
	for _, b in ipairs(blocksOf(model, id, "text")) do
		if b.text:find(want, 1, true) == 1 then return b end
	end
	return nil
end
-- an older save's stocks: the running industry's stock of one cargo holds
-- another, as the rebuild of before built it (after w.boost, which builds
-- the industry again)
local function oldStock(w, ind, from, to)
	local list = w.components[ind].STOCK_LIST.stocks
	local n = 0
	for i = 1, #list do
		if list[i].cargoType == w.cargoId(C(from)) then
			list[i].cargoType = w.cargoId(C(to))
			n = n + 1
		end
	end
	T.eq(n, 1, "one stock of " .. from)
end

------------------------------------------------------------------------
-- the card shows the stocks as built, and what the next rebuild takes
------------------------------------------------------------------------

-- the waiting job sent as a rebuild (the next update)
local function send(w)
	T.worker(ALL, w, { modules = MODULES }).update(nil, w.state, 1)
end
-- the rebuild's params for the chosen cargo (choice.lua), slot by slot
local function slotsOf(p)
	local out = {}
	for k, key in ipairs(choice.SLOT_KEYS) do out[k] = p[key] == choice.NONE and "-" or tostring(p[key]) end
	return table.concat(out, ",")
end
-- the running industry's pollution control stocks, as the card lists them
local function pollutionRows(m)
	local out = {}
	for _, row in ipairs(blocksOf(m, "pollution", "boosters")[1].rows) do out[#out + 1] = row.name end
	return table.concat(out, ",")
end
-- an older save's chemical plant: pollution control's third step built by
-- the tables of before (cement, glass: the construction script's own
-- choice without keys is logs and glass; the logs stock made cement)
local function olderChemPlant(opts)
	local w = H.world2()
	w.year = 1960
	w.industry(500, 400, 3, { boost = (opts or {}).boost, extra = { [pollution.OLD_CHOICE_KEY] = "cement" } })
	w.boost(500, true)
	oldStock(w, 500, "logs", "cement")
	return w
end

T.test("older save: pollution control built with the cargo of before keeps it (「古い貨物のまま残す」) - the card shows it, no note of a change", function()
	local w = olderChemPlant()
	w.counts[500] = { [1] = 50, [2] = 50 }
	local m = readAll(w, 500)
	T.eq(pollutionRows(m), "N:cement,N:glass", "the stocks as built")
	-- kept as its choice: its next rebuild builds the same, nothing to say
	T.eq(noteOf(m, "pollution"), nil, view.texts(m))
	T.eq(noteOf(m, "boost"), nil, "nothing fitted")
end)

T.test("older save: a boost level up leaves pollution control's cargo as built - not held back for the new tables' cargo nobody makes; the rebuild carries it as the slots' memory", function()
	local w = olderChemPlant()
	-- none of the new first slot's candidates made (chemicals its own): the
	-- rebuild of before U2's fix moved the slot onto clay and held the boost
	for _, n in ipairs({ "clay", "stone", "logs", "sand", "fertilizer" }) do w.unmake(n) end
	-- nor the old cargo itself: kept whatever the map makes (not a level up of it)
	w.unmake("cement")
	setBank(w, 400, 5)
	local m = readAll(w, 500)
	local it = buyItem(m, "boost", 1)
	T.truthy(it, view.texts(m))
	T.eq(it.button.enabled, true, tostring(it.button.tip))
	applyKind(w, 400, "boost", 1)
	send(w)
	T.eq(#w.rebuilds, 1, "sent")
	local p = w.rebuilds[1].params
	T.eq(boost.step(p), 1)
	T.eq(slotsOf(p), "cement,glass,-,-", "the old cargo as the slots' keys")
	T.eq(w.logsWith("slot 1 cement (kept)"), 1)
	-- built: the same stocks of pollution control, the keys there now
	w.build()
	send(w)
	w.boost(500, true)
	m = readAll(w, 500)
	T.eq(pollutionRows(m), "N:cement,N:glass")
	T.eq(noteOf(m, "pollution"), nil)
	-- and the next level up of the boost again keeps it (from the keys now)
	setBank(w, 400, 5)
	applyKind(w, 400, "boost", 2)
	send(w)
	T.eq(#w.rebuilds, 2)
	T.eq(slotsOf(w.rebuilds[2].params), "cement,glass,-,-")
end)

T.test("older save: fitting pollution control again (taken out first) chooses by the new tables", function()
	local w = olderChemPlant()
	applyKind(w, 400, "pollution", 0)
	send(w)
	T.eq(#w.rebuilds, 1)
	T.eq(slotsOf(w.rebuilds[1].params), "-,-,-,-", "the memory forgotten with it")
	w.build()
	send(w)
	-- from the first level again (one level up at a time, D-20261201-11)
	applyKind(w, 400, "pollution", 1)
	send(w)
	T.eq(#w.rebuilds, 2)
	-- the new tables on the map: clay first (made)
	T.eq(slotsOf(w.rebuilds[2].params), "clay,-,-,-")
	w.build()
	w.boost(500, true)
	T.eq(pollutionRows(readAll(w, 500)), "N:clay")
	-- up to the third: the second slot from the new table too (glass,
	-- chemicals its own), clay kept
	send(w)
	for step = 2, 3 do
		applyKind(w, 400, "pollution", step)
		send(w)
		w.build()
		send(w)
	end
	T.eq(#w.rebuilds, 4, table.concat(w.logs, "\n"))
	T.eq(slotsOf(w.rebuilds[4].params), "clay,glass,-,-")
	w.boost(500, true)
	T.eq(pollutionRows(readAll(w, 500)), "N:clay,N:glass")
end)

T.test("older save: a newer measure keeps the old cargo still made and adds the new slot; one nobody makes is chosen again when another is made", function()
	local w = H.world2()
	w.year = 1960
	-- the second step of before (one slot, cement; the third is the level
	-- up, one at a time, D-20261201-11)
	w.industry(500, 400, 2, {})
	w.boost(500, true)
	oldStock(w, 500, "logs", "cement")
	applyKind(w, 400, "pollution", 3)
	send(w)
	T.eq(#w.rebuilds, 1)
	T.eq(slotsOf(w.rebuilds[1].params), "cement,glass,-,-", "kept, the second slot from the new table")
	-- the same with cement made by nobody any more: chosen again (clay is made)
	local w2 = H.world2()
	w2.year = 1960
	w2.industry(500, 400, 2, {})
	w2.boost(500, true)
	oldStock(w2, 500, "logs", "cement")
	w2.unmake("cement")
	applyKind(w2, 400, "pollution", 3)
	send(w2)
	T.eq(slotsOf(w2.rebuilds[1].params), "clay,glass,-,-")
end)

T.test("older save: a boost level whose cargo the old pollution control holds (machines at level 5) - that slot chosen again, the note says so before", function()
	-- pollution control of before holding machines (the old fifth step's)
	local w = H.world2()
	w.year = 1960
	w.industry(500, 400, 3, { boost = 4 })
	w.boost(500, true, false, true)
	oldStock(w, 500, "logs", "cement")
	oldStock(w, 500, "glass", "machines")
	setBank(w, 400, 10)
	local m = readAll(w, 500)
	T.eq(pollutionRows(m), "N:cement,N:machines")
	-- with the boost fitted, pollution control never holds a cargo of any
	-- of its levels (choice.resolve's taken): any rebuild chooses that slot
	-- again, and the card says so
	local note = noteOf(m, "pollution")
	T.truthy(note, view.texts(m))
	T.eq(note.text, view.fill(view.STRINGS.renew.en, "N:cement, N:glass"))
	local it = buyItem(m, "boost", 5)
	T.truthy(it, view.texts(m))
	T.eq(it.button.enabled, true, tostring(it.button.tip))
	applyKind(w, 400, "boost", 5)
	send(w)
	T.eq(#w.rebuilds, 1)
	-- machines the boost's now: the slot chooses afresh (glass, made)
	T.eq(slotsOf(w.rebuilds[1].params), "cement,glass,-,-")
end)

T.test("older save: the boost built with planks before the groups - a note on the building material it takes next; the level up names the planks dropped", function()
	local w = H.world2()
	w.year = 1960
	-- a chemical plant (group A) of an older save: no material key, the
	-- construction script built the candidate of every climate (planks)
	w.industry(500, 400, 0, { boost = 2 })
	w.boost(500, false, false, true)
	w.counts[500] = { [1] = 9 }
	local m = readAll(w, 500)
	T.eq(blocksOf(m, "boost", "boosters")[1].rows[1].name, "N:planks")
	local note = noteOf(m, "boost")
	T.truthy(note, view.texts(m))
	T.eq(note.text, view.fill(view.STRINGS.renew.en, "N:bricks"))
	-- level 3 (bricks and coal): the planks of the older stocks go
	setBank(w, 400, 5)
	local it = buyItem(readAll(w, 500), "boost", 3)
	T.truthy(it, "level 3 offered")
	T.eq(it.dropped, view.fill(view.STRINGS.dropped.en, "N:planks"))
	-- the level down (to 1, bricks) is the fitted row's button, nothing dropped said there
	T.eq(blocksOf(readAll(w, 500), "boost", "fitted")[1].down.step, 1)
	-- kept as ours leaves it: no note, and the level up drops nothing
	w.industry(500, 400, 0, { boost = 2, choices = { [choice.MATERIAL_KEY] = "bricks" } })
	w.boost(500, false, false, true)
	m = readAll(w, 500)
	T.eq(noteOf(m, "boost"), nil)
	T.eq(buyItem(m, "boost", 3).dropped, nil)
end)

T.test("older save: the boost of before (0.15 / 0.30 / 0.45, no mark) still billed as it was; the note says what its rebuild takes", function()
	local w = H.world2()
	w.year = 1960
	w.industry(500, 400, 0, { boost = 2 })
	w.boost(500, false, false, true)
	-- the booster of the second level of before
	local rules = w.components[500].STOCK_LIST.rules
	local found = false
	for i = 1, #rules do
		if boost.isOurs({ booster = rules[i].booster, boostFactor = rules[i].boostFactor }) then rules[i].boostFactor, found = 0.30, true end
	end
	T.truthy(found)
	local m = readAll(w, 500)
	T.eq(blocksOf(m, "boost", "upkeep")[1].text, view.money(12 * boost.legacyUpkeep(2, 1, H.CHEM)) .. "/year", "the old upkeep")
	T.truthy(noteOf(m, "boost"), "its stocks are the older ones too")
end)

------------------------------------------------------------------------
-- what a level up newly asks of the map, against the stocks as built
------------------------------------------------------------------------

------------------------------------------------------------------------
-- the boost's fifth level replaces the fourth's cargo (U9)
------------------------------------------------------------------------

T.test("level up 4 -> 5: every cargo of the fourth named as no longer needed; 1 -> 2 (the same cargo) names none", function()
	local w = H.world2()
	w.year = 1960
	w.industry(500, 400, 0, { boost = 4, choices = { [choice.MATERIAL_KEY] = "bricks" } })
	w.boost(500, false, false, true)
	setBank(w, 400, 10)
	local m = readAll(w, 500)
	local it = buyItem(m, "boost", 5)
	T.truthy(it, view.texts(m))
	T.eq(it.dropped, view.fill(view.STRINGS.dropped.en, "N:bricks, N:coal"))
	T.truthy(view.texts(m):find(it.dropped, 1, true), "in the card's texts")
	T.eq(noteOf(m, "boost"), nil, "built as ours leaves it: no note")
	local w2 = H.world2()
	w2.year = 1960
	w2.industry(500, 400, 0, { boost = 1, choices = { [choice.MATERIAL_KEY] = "bricks" } })
	w2.boost(500, false, false, true)
	setBank(w2, 400, 10)
	local it2 = buyItem(readAll(w2, 500), "boost", 2)
	T.truthy(it2); T.eq(it2.dropped, nil)
	-- nothing fitted: nothing to drop
	local w3 = H.world2()
	w3.year = 1960
	w3.industry(500, 400, 0)
	T.eq(buyItem(readAll(w3, 500), "boost", 1).dropped, nil)
end)

------------------------------------------------------------------------
-- the boost's earlier years (D-20261120-26 item 6) and the trade volume
------------------------------------------------------------------------

T.test("older save, earlier years: a level of before out now (1915: level 2 since 1910) - the bank saves for it, nothing cut", function()
	local w = H.world2()
	w.year = 1915
	w.industry(500, 400, 0, { boost = 1, choices = { [choice.MATERIAL_KEY] = "bricks" } })
	setBank(w, 400, 0.4)
	local m = readAll(w, 500)
	local g = blocksOf(m, "boost", "gate")[1]
	T.truthy(g, view.texts(m))
	-- the second level's need (1.5 years, D-20261218-07), saved 0.4 of it, no "from" line
	T.eq(g.later, nil, "level 2 is out (1910)")
	T.near(g.value, 0.4 / 1.5, 0.01, "as items, rounded down")
	-- the monthly pass keeps it (the cap is level 2's need)
	local s = T.worker(ALL, w, { modules = MODULES })
	s.update(nil, w.state, 1)
	T.eq(w.logsWith("cut to"), 0)
	T.near(slice(w).bank["400"].years, 0.4, 1e-6)
	-- 1905: level 2 not out yet, nothing saved for it, the bar from 1910
	local w2 = H.world2()
	w2.year = 1905
	w2.industry(500, 400, 0, { boost = 1, choices = { [choice.MATERIAL_KEY] = "bricks" } })
	setBank(w2, 400, 0.4)
	local g2 = blocksOf(readAll(w2, 500), "boost", "gate")[1]
	T.eq(g2.later, view.fill(view.STRINGS.gate_from.en, 1910))
	T.near(g2.value, 0, 1e-6)
	-- every level is out by 2030 as before; at 1980 level 6 is out (2010 before)
	T.eq(boost.unlocked(1980), 6); T.eq(boost.unlocked(2029), 6); T.eq(boost.unlocked(2030), 7)
end)

------------------------------------------------------------------------
-- the model's edge cases
------------------------------------------------------------------------

T.test("model: renew and dropped absent, empty or odd - no line, nothing raises", function()
	local function tr(k) return view.STRINGS[k] and view.STRINGS[k].en or ("<" .. k .. ">") end
	local function sec(extra)
		local s = { kind = "boost", status = "ok", step = 2, live = { running = true, stocks = {} }, needs = {}, upkeep = 1,
			options = { { step = 3, cost = 1, upkeep = 1, needs = {}, open = true } } }
		for k, v in pairs(extra or {}) do s[k] = v end
		return s
	end
	local function model(s) return view.model({ status = "ok", construction = 1, balance = 1e9, sections = { s } }, tr) end
	for _, case in ipairs({ {}, { renew = {} }, { renew = { names = {} } }, { renew = "x" }, { renew = { names = "x" } } }) do
		local m = model(sec(case))
		T.eq(view.texts(m):find("earlier version", 1, true), nil)
	end
	for _, d in ipairs({ {}, "x", false }) do
		local s = sec()
		s.options[1].dropped = d
		T.eq(buyItem(model(s), "boost", 3).dropped, nil, tostring(d))
	end
	-- a name that is not a string is shown as text
	local s = sec({ renew = { names = { "A", 5 } } })
	s.options[1].dropped = { "B", 7 }
	local m = model(s)
	T.truthy(view.texts(m):find("to take A, 5.", 1, true), view.texts(m))
	T.eq(buyItem(m, "boost", 3).dropped, "No longer needed from this level: B, 7")
	-- the renew line sits under the cargo, before the upkeep
	local part = cardOf(m, "boost").parts[#cardOf(m, "boost").parts]
	local at, up
	for i, b in ipairs(part) do
		if b.t == "text" and b.text:find("earlier version", 1, true) then at = i end
		if b.t == "upkeep" then up = up or i end
	end
	T.truthy(at and up and at == up - 1, tostring(at) .. " " .. tostring(up))
	-- the widgets: the dropped line under the item's cargo, an annotation
	local B = T.mock.builtin()
	local cards = view.cards(B.b, m, {})
	local seen = false
	local function walk(t)
		if type(t) ~= "table" then return end
		if t.w == "TextView" and t.text == "No longer needed from this level: B, 7" then
			seen = true
			T.truthy(tostring(t.meta.class):find("font-scale-annotation", 1, true))
			T.eq(tostring(t.meta.class):find("aom-note", 1, true), nil, "not grey")
		end
		for _, v in pairs(t) do if type(v) == "table" then walk(v) end end
	end
	for _, c in ipairs(cards) do for _, ch in ipairs(c.children) do walk(B.tree(ch)) end end
	T.truthy(seen, "drawn")
end)

T.test("renew only for an older save: stocks unlike the keys of ours get no note (no 'earlier version' within one); without keys, a slot missing gets it; a request with the running industry unreadable still goes", function()
	local w = H.world2()
	w.year = 1960
	w.industry(500, 400, 3, { choices = { [choice.SLOT_KEYS[1]] = "clay", [choice.SLOT_KEYS[2]] = "glass" } })
	w.boost(500, true)
	-- the glass stock holds clay: a part of the step's, under keys of ours
	oldStock(w, 500, "glass", "clay")
	T.eq(noteOf(readAll(w, 500), "pollution"), nil, "keys of ours: not an earlier version")
	-- world.live raising in the game script: the request is not lost for it
	w.industry(510, 410, 0)
	w.components[510].STOCK_LIST.ruleDatas = setmetatable({}, { __index = function() error("unreadable") end, __len = function() error("unreadable") end })
	setBank(w, 410, 5)
	applyKind(w, 410, "boost", 1)
	T.truthy(slice(w).jobs["410"], "queued")
	T.eq(slice(w).jobs["410"].step, 1)
	-- an older save (no keys) whose stocks hold cement twice: the second
	-- slot is chosen again at the next rebuild, said so (a world of its own)
	local w2 = olderChemPlant()
	oldStock(w2, 500, "glass", "cement")
	local note = noteOf(readAll(w2, 500), "pollution")
	T.truthy(note)
	T.eq(note.text, view.fill(view.STRINGS.renew.en, "N:cement, N:glass"))
	T.eq(note.class, "ann"); T.eq(note.muted, nil, "a note, not grey: it still works")
end)

T.test("older save, a tropical saw mill: its old chemicals do not hold the boost's building material back (the boost first; the slot chosen again)", function()
	-- a saw mill (C): planks its own; on a tropical map of the start nobody
	-- makes bricks, cement or sand, so chemicals is its material
	local own = { { type = "INPUT_STOCK", cargoType = C("logs") }, { type = "OUTPUT_STOCK", cargoType = C("planks") },
		{ type = "OUTPUT_STOCK", cargoType = C("sawdust") } }
	local made = { logs = true, planks = true, chemicals = true, fuel = true, fertilizer = true }
	local function info(legacy, b)
		return { group = "C", listGroup = "C", stocks = own, kept = { slots = { "chemicals" } }, boost = b, pollution = 1,
			made = function(c) return made[pollution.short(c)] == true end, legacy = legacy }
	end
	-- the boost fitted now (level 1): chemicals its material, made, nothing greyed
	local res = choice.resolve(info(true, 1))
	T.eq(res.material, "chemicals"); T.eq(next(res.unmade), nil)
	T.eq(res.slots[1], "fertilizer", "the slot chosen again, the boost's chemicals taken")
	-- the boost not fitted: the old chemicals stay
	T.eq(choice.resolve(info(true, 0)).slots[1], "chemicals")
	-- a memory of ours (not legacy) keeps the rule of U2: the boost chosen
	-- later passes over what pollution control keeps
	local ours = choice.resolve(info(false, 1))
	T.eq(ours.material, "bricks"); T.truthy(ours.unmade.bricks)
end)

T.test("older save: pollution control's stocks unreadable at a request - its memory lost, said once in the log", function()
	local w = olderChemPlant()
	-- the running stock list gone (world.live reads nothing)
	w.components[500].STOCK_LIST = nil
	setBank(w, 400, 5)
	applyKind(w, 400, "boost", 1)
	T.eq(w.logsWith("an older save's pollution control stocks could not be read"), 1, table.concat(w.logs, "\n"))
end)
