local T = ...

local f = T.feature("prosperity_xp")
local model = require "hummer_age_of_mobility::/features/prosperity_xp/model.lua"
local card = require "hummer_age_of_mobility::/features/prosperity_xp/card.lua"
local psxModel = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

local MONTH = 1e9
local PASSENGERS = 0

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.prosperity_xp
end

-- Towns 1 (Lv12), 2 (Lv11), 3 (Lv14); w.supply[town] = { residential = {...},
-- commercial = {...}, industrial = {...} } of { cargoTypeId, supply, demand }
-- as base's town_util.getCargoSupplyDemands hands them; w.level[town] the
-- level (the mock's experience is the level itself).
local function world()
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return 12 * MONTH end
	api.res.cargoTypeRep = {
		getPassengerCargoTypeId = function() return PASSENGERS end,
		get = function(id) return { name = "cargo" .. tostring(id), icon = "icon" .. tostring(id) .. ".tga" } end,
	}
	w.level = { [1] = 12, [2] = 11, [3] = 14 }
	w.supply = {}
	w.supplyCalls = 0
	for t in pairs(w.level) do w.add(t, "TOWN", { developmentActive = true }) end
	w.modules["/game_mechanics/towns/town_cargo_util.tl"] = {
		getTownCargoState = function(town) return { experience = w.level[town] } end,
		getLevelAndFraction = function(exp) return exp, 0 end,
	}
	w.modules["/game_mechanics/towns/town_util.tl"] = {
		getCargoSupplyDemands = function(town)
			w.supplyCalls = w.supplyCalls + 1
			return w.supply[town] or {}
		end,
	}
	w.gameTime = 10 * MONTH + MONTH / 2
	return w
end

local function e(id, supply, demand) return { cargoTypeId = id, supply = supply, demand = demand } end

local function nextMonth(w, gs)
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
end

local function worker(w) return T.worker("prosperity_xp", w) end

------------------------------------------------------------------------
-- model
------------------------------------------------------------------------

T.test("options: on by default, strings valid", function()
	T.eq(T.options({ f }, {}).prosperity_xp.enabled, true)
	T.eq(T.options({ f }, { prosperity_xp = 1 }).prosperity_xp.enabled, false)
	T.eq(#T.registry.validate(f, "prosperity_xp"), 0)
end)

T.test("shares: land uses added up per type, no demand and passengers left out, capped at 1", function()
	local s = model.shares({
		{ e(PASSENGERS, 50, 100) },
		{ e(5, 10, 40), e(6, 0, 0), e(7, 80, 40) },
		{ e(5, 30, 40) },
	}, PASSENGERS)
	T.near(s["5"], 0.5, 1e-9, "(10 + 30) / (40 + 40)")
	T.eq(s["6"], nil, "no demand: not counted")
	T.eq(s["7"], 1)
	T.eq(s["0"], nil, "passengers")
	-- odd input
	T.eq(next(model.shares(nil)), nil)
	T.eq(next(model.shares({ {}, { "x", { demand = 5 } } })), nil)
	T.eq(model.shares({ { e(9, -5, 10) } })["9"], 0)
end)

T.test("history: newest last, 3 months, types no longer demanded drop out", function()
	local h = nil
	for i = 1, 5 do h = model.push(h, { a = i / 10, b = 1 }) end
	T.eq(#h.a, 3)
	T.near(h.a[1], 0.3, 1e-9)
	T.near(h.a[3], 0.5, 1e-9)
	h = model.push(h, { a = 1, c = 0.7 })
	T.eq(h.b, nil)
	T.eq(#h.c, 1)
	T.eq(#h.a, 3)
end)

T.test("stable: 3 months, something every month, on average half the demand", function()
	T.eq(model.stable({ 1, 1 }), false, "two months are not enough")
	T.eq(model.stable({ 0.6, 0.6, 0.6 }), true)
	T.eq(model.stable({ 0.5, 0.5, 0.5 }), true, "exactly half")
	T.eq(model.stable({ 0.4, 0.5, 0.5 }), false, "mean below half")
	T.eq(model.stable({ 1, 0, 1 }), false, "a month with nothing")
	T.eq(model.stable({ 0.2, 0.9, 0.9 }), true, "one weak month on a good average")
	T.eq(model.stable({ 0, 1, 1, 1 }), true, "only the last 3 count")
	T.eq(model.stable(nil), false)
end)

T.test("count: steadily delivered of demanded, missing least served first", function()
	local h = { a = { 1, 1, 1 }, b = { 0, 0, 0.1 }, c = { 0.5, 0.5, 0.4 }, d = { 1, 1 } }
	local have, need, missing = model.count(h)
	T.eq(have, 1)
	T.eq(need, 4)
	T.eq(table.concat(missing, ","), "b,c,d")
	have, need, missing = model.count({})
	T.eq(have + need + #missing, 0)
end)

T.test("multiplier: Lv12 and up only, x1.0 - x1.5 in proportion", function()
	T.eq(model.multiplier(11, 4, 4), 1, "below Lv12 nothing")
	T.eq(model.multiplier(nil, 4, 4), 1, "unknown level")
	T.eq(model.multiplier(12, 0, 0), 1, "nothing demanded")
	T.eq(model.multiplier(12, 0, 4), 1)
	T.near(model.multiplier(12, 2, 4), 1.25, 1e-9)
	T.near(model.multiplier(20, 4, 4), 1.5, 1e-9)
	T.near(model.multiplier(12, 9, 4), 1.5, 1e-9, "never above the top")
	for need = 1, 12 do
		for have = 0, need do
			local m = model.multiplier(12, have, need)
			T.truthy(m >= 1 and m <= model.TUNING.maxMultiplier + 1e-9, "in range")
		end
	end
end)

T.test("with speed: the extras add up, they do not multiply", function()
	local s = { towns = { ["1"] = { mult = 1.5 }, ["2"] = { mult = 1 }, ["3"] = { mult = "x" } } }
	T.near(model.extra(s, 1), 0.5, 1e-9)
	T.eq(model.extra(s, 2), 0)
	T.eq(model.extra(s, 3), 0)
	T.eq(model.extra(s, 4), 0)
	T.eq(model.extra(nil, 1), 0)
	T.near(model.combine(1.5, 0.5), 2.0, 1e-9, "x1.5 + x1.5 = x2.0, not x2.25")
	T.near(model.combine(1, 0.25), 1.25, 1e-9)
	T.eq(model.combine(1.2, -1), 1.2)
	-- and into passenger_speed_xp's bonus: 10 arrivals x 5 x (2.0 - 1)
	T.near(psxModel.bonus({ 10, 0, 0 }, 5, 1, model.combine(1.5, 0.5), 1), 50, 1e-9)
end)

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

local function served(w)
	w.supply[1] = { commercial = { e(5, 30, 40), e(6, 40, 40) }, industrial = { e(7, 0, 20), e(8, 5, 50) } }
	w.supply[2] = { commercial = { e(5, 40, 40) } }
	w.supply[3] = { commercial = T.mock.userdata({ e(5, 40, 40) }), industrial = T.mock.userdata({ e(7, 20, 20) }) }
end

T.test("representative: after 3 months of service the Lv12 town has 2/4 types, x1.25; Lv11 is left out", function()
	local w = world()
	served(w)
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local s = slice(w)
	T.eq(s.month, 10)
	T.eq(s.towns["1"].need, 4)
	T.eq(s.towns["1"].have, 0, "one reading is not steady")
	T.eq(s.towns["1"].mult, 1)
	T.eq(s.towns["2"], nil, "Lv11: not read")
	nextMonth(w, gs)
	nextMonth(w, gs)
	s = slice(w)
	T.eq(s.towns["1"].have, 2)
	T.near(s.towns["1"].mult, 1.25, 1e-9)
	T.eq(s.towns["1"].level, 12)
	-- least served first: 7 (none), then 8 (a tenth)
	T.eq(table.concat(s.towns["1"].missing, ","), "7,8")
	-- userdata lists of Lv14: both types
	T.eq(s.towns["3"].have, 2)
	T.near(s.towns["3"].mult, 1.5, 1e-9)
	-- one summary line a month
	T.eq(w.logsWith("prosperity_xp: prosperity towns 2 > 0"), 3)
	T.eq(w.logsWith("e1 Lv12 2/4 x1.25 missing cargo7,cargo8;"), 1)
end)

T.test("once a month: further updates of the month read nothing; a new worker neither", function()
	local w = world()
	served(w)
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local calls = w.supplyCalls
	T.eq(calls, 2, "the two Lv12+ towns")
	gs.update(nil, w.state, 1)
	worker(w).update(nil, w.state, 1)
	T.eq(w.supplyCalls, calls)
	nextMonth(w, worker(w))
	T.eq(w.supplyCalls, calls + 2)
end)

T.test("a town reaching Lv12 starts counting then; a gap in delivery resets the count", function()
	local w = world()
	served(w)
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(slice(w).towns["2"], nil)
	w.level[2] = 12
	nextMonth(w, gs)
	T.eq(slice(w).towns["2"].need, 1)
	nextMonth(w, gs)
	nextMonth(w, gs)
	T.eq(slice(w).towns["2"].have, 1)
	w.supply[2] = { commercial = { e(5, 0, 40) } }
	nextMonth(w, gs)
	T.eq(slice(w).towns["2"].have, 0, "a month with nothing")
	T.eq(slice(w).towns["2"].mult, 1)
end)

T.test("edge cases: no town_util, no level, gone town, empty supply", function()
	local w = world()
	w.modules["/game_mechanics/towns/town_util.tl"] = nil
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(next(slice(w).towns), nil)
	T.eq(w.logsWith("supply unreadable 2"), 1, "the failed reads are told")
	-- level unreadable
	w = world()
	w.modules["/game_mechanics/towns/town_cargo_util.tl"].getTownCargoState = function() error("no state") end
	gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(next(slice(w).towns), nil)
	-- empty supply: counted with nothing demanded, x1
	w = world()
	gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(slice(w).towns["1"].need, 0)
	T.eq(slice(w).towns["1"].mult, 1)
	-- no ug_require at all
	w = world()
	_G.ug_require = nil
	gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(next(slice(w).towns), nil)
end)

T.test("switched off: nothing read or saved; onDisable clears the counts", function()
	local w = world()
	served(w)
	local gs = worker(w)
	for _ = 1, 3 do nextMonth(w, gs) end
	T.truthy(slice(w).towns["1"].have > 0)
	w.modParams = { prosperity_xp = 1 }
	gs = worker(w)
	gs.update(nil, w.state, 1)
	T.eq(next(slice(w).towns), nil, "onDisable")
	local calls, sets = w.supplyCalls, w.state.sets
	nextMonth(w, gs)
	nextMonth(w, gs)
	T.eq(w.supplyCalls, calls)
	T.eq(w.state.sets, sets)
end)

T.test("broken state: nothing read", function()
	local w = world()
	served(w)
	local gs = worker(w)
	w.state.get = function() error("busy") end
	gs.update(nil, w.state, 1)
	nextMonth(w, gs)
	T.eq(w.supplyCalls, 0)
	T.eq(w.state.data, nil)
end)

------------------------------------------------------------------------
-- with passenger_speed_xp: one send, the extras added
------------------------------------------------------------------------

-- passenger_speed_xp's arrivals of town 1 (four, slow unless fast) and
-- prosperity_xp's saved slice. fast = "out": fast and from town 2, a
-- neighbour (tier 1), the class speed rates; otherwise in town (tier 0),
-- which speed never rates (D-20261126-04), fast or not.
local function arrivalsWorld(prosMult, fast)
	local w = world()
	w.year = 1965
	w.rep = w.genericRep({ { "::/game_mechanics/towns/town_growth_config.res", { expPerPersonArriveAtTown = 5 } } })
	local function building(b, town, x)
		w.add(b, "TOWN_BUILDING", { town = town })
		w.add(b, "BOUNDING_VOLUME", { bbox = { min = { x = x - 5, y = -5 }, max = { x = x + 5, y = 5 } } })
	end
	building(101, 1, 0)
	building(102, 1, 2000)
	-- 4800 m from 102: ratio far above 2 in 200 s (1965 Europe 10.4 km/h)
	w.neighbours(1, 2)
	building(201, 2, 6800)
	local origin = fast == "out" and 201 or 101
	w.state.data = { f = { prosperity_xp = { month = 10, towns = { ["1"] = { level = 12, have = 4, need = 4, mult = prosMult, hist = {}, missing = {} } } } },
		v = { prosperity_xp = 1 } }
	local list = {}
	for i = 1, 4 do
		local p = 5000 + i
		local now, secs = w.gameTime, fast and 200 or 5000
		local dep = now - secs * 1000
		w.add(p, "SIM_PERSON", { targetOrAtEntity = 102, lastMoveMode = 2, destinations = T.mock.userdata({ origin, 102, -1 }), lastNonResType = 0 })
		w.add(p, "LOG_BOOK", { name2log = {
			happiness_residential = { times = T.mock.userdata({ dep - 5000000, dep }), values = T.mock.userdata({ 50, 50 }) },
			happiness_walk = { times = T.mock.userdata({ dep + 60000, now }), values = T.mock.userdata({ 50, 50 }) } },
			refEntity2name2log = { [9001] = { happiness_vehicle = { times = T.mock.userdata({ dep + 100000 }), values = T.mock.userdata({ 50 }) } } } })
		list[i] = p
	end
	w.arrivals = list
	return w
end

local function sentTo(w, town)
	local n = 0
	for _, c in ipairs(w.sent) do
		if c.name == "_debugAddExperience" and c.p.entity == town then n = n + c.p.amount end
	end
	return n
end

local function runSpeedMonth(w)
	local offset = psxModel.offset
	psxModel.offset = function() return 0 end
	local old = psxModel.TUNING.fullWeightSamples
	psxModel.TUNING.fullWeightSamples = 1
	local ok, err = pcall(function()
		local gs = T.worker({ "passenger_speed_xp", "prosperity_xp" }, w)
		gs.update(nil, w.state, 1)
		gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(w.arrivals) })
		w.gameTime = w.gameTime + MONTH
		gs.update(nil, w.state, 1)
	end)
	psxModel.offset = offset
	psxModel.TUNING.fullWeightSamples = old
	if not ok then error(err, 0) end
end

T.test("with speed: slow trips, prosperity x1.5 -> 4 arrivals x 5 x 0.5", function()
	local w = arrivalsWorld(1.5, false)
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 10)
	T.eq(w.logsWith("+ prosperity 0.50"), 2, "monthly line and breakdown")
end)

T.test("with speed (index order: passenger_speed_xp closes the month before prosperity_xp reads): fast trips x1.5 and prosperity x1.5 add up to x2.0 (40), not x2.25 (50)", function()
	-- 4 arrivals from the neighbour (tier 1): 4 x 5 x 2 = 40 base
	local w = arrivalsWorld(1.5, "out")
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 40)
end)

T.test("with speed: prosperity_xp off adds nothing (speed alone: 20)", function()
	local w = arrivalsWorld(1.5, "out")
	w.modParams = { prosperity_xp = 1 }
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 20)
	T.eq(w.logsWith("+ prosperity 0"), 0)
end)

-- D-20261126-04: speed no longer rates trips within a town, prosperity
-- still applies to them as before
T.test("with speed: fast trips in town get prosperity's extra only (speed x1): 4 x 5 x 0.5", function()
	local w = arrivalsWorld(1.5, true)
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 10)
	T.eq(w.logsWith("x1.00/x1.00 + prosperity 0.50"), 1, "breakdown: speed x1 in town")
end)

T.test("with speed: a town below Lv12 has no entry, so speed alone", function()
	local w = arrivalsWorld(1.5, false)
	w.state.data.f.prosperity_xp.towns = {}
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 0)
end)

------------------------------------------------------------------------
-- the town card
------------------------------------------------------------------------

local function tr(key) return card.STRINGS[key].ja end

local function icon(k) return "cg" .. k .. ".tga" end
-- a history where types 5 and 6 are steady (3 months, enough) and 7, 8 not
local HIST = { ["5"] = { 1, 1, 1 }, ["6"] = { 0.8, 0.6, 0.7 }, ["7"] = { 0, 0, 0 }, ["8"] = { 0.1, 0.1, 0.1 } }

T.test("card: the cargo icons (delivered first, the rest faded with why), count, effect on", function()
	local c = card.build({ tr = tr, entry = { level = 12, have = 2, need = 4, mult = 1.25, hist = HIST, missing = { "7", "8" } },
		names = function(k) return k == "7" and "工具" or nil end, icons = icon })
	T.eq(c.title, "豊かさ")
	T.eq(c.state, "ok")
	T.eq(#c.cargos, 4)
	local keys = {}
	for i, g in ipairs(c.cargos) do keys[i] = g.icon .. (g.ok and "+" or "-") end
	-- delivered by key, then the least served first (model.count)
	T.eq(table.concat(keys, " "), "cg5.tga+ cg6.tga+ cg7.tga- cg8.tga-")
	T.eq(c.cargos[1].tip, "5", "a delivered type: its name (the key without one)")
	T.eq(c.cargos[3].tip, "工具（まだ安定して届いていない）")
	T.eq(c.count, "2/4 種類が安定して届いています")
	T.truthy(c.countTip:find("3か月続けて", 1, true) and c.countTip:find("50%", 1, true), c.countTip)
	T.eq(c.xp.label, "+25%")
	T.eq(c.xp.tooltip, "旅客の到着による町の経験値")
	T.eq(c.xp.on, true)
	T.eq(c.note, nil)
end)

T.test("card: below Lv12, not measured, nothing demanded, all delivered, no icons, no history", function()
	local below = card.build({ tr = tr, level = 9 })
	T.eq(below.state, "below")
	T.eq(below.note.text, "Lv12 から有効になります（この町は Lv9）")
	-- a state the player cannot change: grey, not the warning yellow
	T.eq(below.note.class, "aom-note")
	T.eq(card.build({ tr = tr, level = 13 }).note.class, "aom-note", "not measured yet: grey too")
	T.eq(card.build({ tr = tr, entry = { level = 12, have = 0, need = 0, mult = 1 } }).note.class, "aom-note", "no demand: grey too")
	T.eq(below.note.text:find("効きます", 1, true), nil, "worded 有効になります")
	T.eq(below.cargos, nil, "no icons without a reading")
	T.eq(card.build({ tr = tr, level = 13 }).note.text, tr("card_waiting"))
	T.eq(card.build({ tr = tr }).state, "waiting")
	T.eq(card.build({ tr = tr, entry = 5 }).state, "waiting", "a broken entry")
	local none = card.build({ tr = tr, entry = { level = 12, have = 0, need = 0, mult = 1 } })
	T.eq(none.state, "no_demand")
	T.eq(none.note.text, tr("card_no_demand"))
	local allH = { ["5"] = { 1, 1, 1 }, ["6"] = { 1, 1, 1 }, ["7"] = { 1, 1, 1 } }
	local all = card.build({ tr = tr, entry = { level = 12, have = 3, need = 3, mult = 1.5, hist = allH, missing = {} }, icons = icon })
	T.eq(all.count, "3/3 種類が安定して届いています")
	T.eq(all.xp.label, "+50%")
	for _, g in ipairs(all.cargos) do T.eq(g.ok, true) end
	-- nothing steady: the effect is off at +0%
	local zero = card.build({ tr = tr, entry = { level = 12, have = 0, need = 4, mult = 1, hist = HIST }, icons = icon })
	T.eq(zero.xp.label, "+0%")
	T.eq(zero.xp.on, false)
	-- no icon for a type: it is left out of the icons, still counted
	local noIcon = card.build({ tr = tr, entry = { level = 12, have = 2, need = 4, mult = 1.25, hist = HIST },
		icons = function(k) return k ~= "6" and icon(k) or nil end })
	T.eq(#noIcon.cargos, 3)
	T.eq(noIcon.count, "2/4 種類が安定して届いています")
	T.eq(#card.build({ tr = tr, entry = { level = 12, have = 2, need = 4, mult = 1.25, hist = HIST } }).cargos, 0, "no icons function")
	-- an entry without history (older form): the saved missing list only
	local old = card.build({ tr = tr, entry = { level = 12, have = 0, need = 2, mult = 1, missing = { "1", "2" } }, icons = icon })
	T.eq(#old.cargos, 2)
	T.eq(old.cargos[1].ok, false)
	-- a broken history list: left out, no error
	local bad = card.build({ tr = tr, entry = { level = 12, have = 1, need = 2, mult = 1.25, hist = { ["5"] = { 1, 1, 1 }, ["6"] = 3 } }, icons = icon })
	T.eq(#bad.cargos, 1)
	-- a town gone below the level keeps its entry: the warning under it
	local fell = card.build({ tr = tr, entry = { level = 11, have = 2, need = 4, mult = 1, hist = HIST }, icons = icon })
	T.eq(fell.state, "ok")
	T.eq(fell.note.text, "Lv12 から有効になります（この町は Lv11）")
end)

T.test("card through the GUI script: read event answers the card, other events nothing; off: nothing", function()
	local w = world()
	served(w)
	local gs = worker(w)
	for _ = 1, 3 do nextMonth(w, gs) end
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	local c = gs.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { town = 1 })
	T.eq(c.count, "2/4 種類が安定して届いています")
	T.eq(c.xp.label, "+25%")
	T.inLanguage("fr", function()
		T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { town = 1 }).xp.label, "+25\194\160%", "the player's language")
	end)
	-- names and icons read in the GUI (cargoTypeRep)
	T.eq(c.cargos[1].icon, "icon5.tga")
	T.eq(c.cargos[3].tip, "cargo7（まだ安定して届いていない）")
	-- Lv11 town: its level read in the GUI
	T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { town = 2 }).note.text,
		"Lv12 から有効になります（この町は Lv11）")
	T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, {}), nil)
	T.eq(gs.guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, "other", { town = 1 }), nil)
	w.modParams = { prosperity_xp = 1 }
	T.eq(worker(w).guiHandleEvent(nil, w.state, w.guiState, "", card.UI_ID, card.EV_READ, { town = 1 }), nil)
	_G.app = nil
end)

T.test("card: the plugin res names the exported recipe on the town window's extension point", function()
	local env = setmetatable({}, { __index = _G })
	local chunk = assert(loadfile(T.root .. "/content/features/prosperity_xp/town_card.res.lua", "t", env))
	chunk()
	local d = env.data()
	T.eq(d.type, "react-plugin ::TownEowExtensionPoint")
	T.eq(d.data.filePath, "hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard")
end)

-- react mock: one recipe rendered by hand, its onMount / onEvent handlers kept
local function mockReact()
	local R = { mounts = {}, handlers = {}, states = {}, n = 0, plugins = {} }
	R.RegisterRecipe = function(_name, fn) return function(p) return fn(p) end end
	R.RegisterPluginRecipe = function(ext, name, fn)
		R.plugins[#R.plugins + 1] = { ext = ext, name = name }
		R.fn = fn
		return { recipe = name }
	end
	R.useState = function(init)
		R.n = R.n + 1
		local k = R.n
		if R.states[k] == nil then R.states[k] = { v = init } end
		local cell = R.states[k]
		return { old = function() return cell.v end, set = function(_, x) cell.v = x end }
	end
	R.onMount = function(fn) R.mounts[#R.mounts + 1] = fn end
	R.onEvent = function(name, fn) R.handlers[name] = fn end
	R.render = function(params)
		R.n, R.mounts, R.handlers = 0, {}, {}
		return R.fn({ is_react_ref_info = true }, params)
	end
	return R
end

local function mockBuiltin()
	local b = { type = { Orientation = { Horizontal = "h", Vertical = "v" } } }
	return setmetatable(b, { __index = function(_, name)
		return function(p)
			local t = { w = name }
			for k, v in pairs(p or {}) do t[k] = v end
			return t
		end
	end })
end

local function texts(tree, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == "TextView" then out[#out + 1] = tree.text end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then texts(v, out) end
	end
	return out
end

-- every widget of kind w in a tree
local function find(tree, w, out)
	out = out or {}
	if type(tree) ~= "table" then return out end
	if tree.w == w then out[#out + 1] = tree end
	for k, v in pairs(tree) do
		if type(v) == "table" and k ~= "type" then find(v, w, out) end
	end
	return out
end

local function townCardWorld(withGru)
	local w = world()
	local R, B = mockReact(), mockBuiltin()
	w.modules["/gui/main/react.lua"] = R
	w.modules["/gui/main/builtin.lua"] = B
	w.modules["/gui/entity_window/town/town_eow.script.tl"] = { TownEowExtensionPoint = "TEOW" }
	w.modules["/gui/main/content_card.tl"] = {
		ContentCard = function(p) return { w = "ContentCard", title = p.title, body = p.extraChildrenPermanent } end,
	}
	if withGru then
		w.modules["/gui/main/gui_react_util.tl"] = {
			IconLabelIndicator = function(p) local t = { w = "IconLabelIndicator" } for k, v in pairs(p) do t[k] = v end return t end,
		}
	end
	return w, R
end

local ANSWER = { title = "豊かさ", state = "ok",
	cargos = { { name = "食品", icon = "food.tga", ok = true, tip = "食品" }, { name = "紙", icon = "paper.tga", ok = false, tip = "紙（まだ）" } },
	count = "1/2 種類が安定して届いています", countTip = "rule", xp = { label = "+25%", tooltip = "xp", on = true } }

T.test("card in the town window: empty until the GUI script answers, then the design's rows; no API in the render", function()
	local w, R = townCardWorld(true)
	local answer = nil
	local reads = {}
	api.gui = { fireGuiScriptEvent = function(id, name, p) reads[#reads + 1] = { id, name, p } return answer end }
	local exported = T.mock.useFn("hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard")
	T.eq(exported.recipe, "AoM_ProsperityCard")
	T.eq(R.plugins[1].ext, "TEOW")
	-- the render itself does not call the API
	local tree = R.render({ entityId = 1 })
	T.eq(#reads, 0)
	T.eq(#texts(tree), 0, "nothing before an answer")
	T.eq(tree.w, "BoxLayout", "a layout root")
	-- mounted: asks; the feature off answers nothing
	for _, m in ipairs(R.mounts) do m() end
	T.eq(#reads, 1)
	T.eq(reads[1][1], card.UI_ID)
	T.eq(reads[1][2], card.EV_READ)
	T.eq(reads[1][3].town, 1)
	T.eq(#texts(R.render({ entityId = 1 })), 0)
	-- a TICK with an answer: heading, ContentCard, the rows
	answer = ANSWER
	R.handlers[card.EV_TICK]()
	tree = R.render({ entityId = 1, gameCtx = {} })
	T.eq(tree.meta.class, "box-plugin-vertical-space")
	-- the title with the AoM tag above the card (logo.lua cardHeading)
	local box = tree.children[1]
	T.eq(box.children[1].meta.class, "aom-card-heading")
	T.eq(box.children[1].layout.children[1].text, "豊かさ")
	T.eq(box.children[2].w, "ContentCard")
	T.eq(box.children[2].title, nil, "no second title")
	T.eq(table.concat(texts(tree), "|"), "豊かさ|1/2 種類が安定して届いています", "the heading, then the count")
	-- the count's tooltip is the rule; the cargo icons in a FlowLayout,
	-- the missing one faded, each with its tooltip
	local count = find(tree, "TextView")[2]
	T.eq(count.meta.tooltip, "rule")
	T.eq(count.meta.class, "font-scale-body")
	local flow = find(tree, "FlowLayout")[1]
	T.eq(#flow.children, 2)
	T.eq(flow.children[1].path, "food.tga")
	T.eq(flow.children[1].meta.class, "aom-cargo")
	T.eq(flow.children[2].meta.class, "aom-cargo, aom-cargo-missing")
	T.eq(flow.children[2].meta.tooltip, "紙（まだ）")
	-- the effect as base's booster: IconLabelIndicator in a boosted cell
	-- of a booster-widget, the circle_check beside it
	local ili = find(tree, "IconLabelIndicator")[1]
	T.eq(ili.iconPath, "::/gui/entity_window/icons/building_house_arrow_up.tga")
	T.eq(ili.label, "+25%")
	T.eq(ili.tooltip, "xp")
	T.eq(ili.meta.class, "boost-factor-indicator")
	local comps = find(tree, "Component")
	local widget, boosted, tick
	for _, c in ipairs(comps) do
		if c.meta and c.meta.class == "booster-widget, aom-effect" then widget = c end
		if c.meta and c.meta.class == "boosted" then boosted = (boosted or 0) + 1 end
	end
	for _, im in ipairs(find(tree, "ImageView")) do if im.meta and im.meta.class == "boost-tick-icon" then tick = im end end
	T.truthy(widget, "booster-widget, taking no free width (aom-effect)")
	-- the icons and the count take the row's free width; no spacer
	local row = box.children[2].body[1].children[1]
	T.eq(#row.children, 2)
	T.eq(row.children[1].meta.class, "aom-grow-box")
	T.eq(boosted, 2, "both cells boosted while it works")
	T.eq(tick.path, "::/gui/entity_window/icons/circle_check.tga")
	-- off: no cell boosted
	answer = { title = "豊かさ", state = "ok", cargos = {}, count = "0/2", xp = { label = "+0%", on = false } }
	R.handlers[card.EV_TICK]()
	boosted = 0
	for _, c in ipairs(find(R.render({ entityId = 1, gameCtx = {} }), "Component")) do
		if c.meta and c.meta.class == "boosted" then boosted = boosted + 1 end
	end
	T.eq(boosted, 0)
	-- a note only (below the level): one annotation in warning
	answer = { title = "豊かさ", state = "below", note = { text = "Lv12 から", class = "aom-note" } }
	R.handlers[card.EV_TICK]()
	local tv = find(R.render({ entityId = 1, gameCtx = {} }), "TextView")
	T.eq(#tv, 2)
	T.eq(tv[2].text, "Lv12 から")
	T.eq(tv[2].meta.class, "font-scale-annotation, aom-note")
	-- without content_card (or gameCtx): still drawn, plain rows
	package.loaded["hummer_age_of_mobility::/features/prosperity_xp/town_card.script.lua"] = nil
	w.modules["/gui/main/content_card.tl"] = nil
	T.mock.useFn("hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard")
	R.states = {}
	answer = ANSWER
	R.render({ entityId = 1 })
	for _, m in ipairs(R.mounts) do m() end
	T.eq(table.concat(texts(R.render({ entityId = 1 })), "|"), "豊かさ|1/2 種類が安定して届いています")
end)

T.test("card without base's gui_react_util: the effect as plain icon and label; odd data does not raise", function()
	local w, R = townCardWorld(false)
	local answer = ANSWER
	api.gui = { fireGuiScriptEvent = function() return answer end }
	T.mock.useFn("hummer_age_of_mobility::/features/prosperity_xp/town_card.script@AoM_ProsperityCard")
	R.render({ entityId = 1 })
	for _, m in ipairs(R.mounts) do m() end
	local tree = R.render({ entityId = 1, gameCtx = {} })
	T.eq(#find(tree, "IconLabelIndicator"), 0)
	T.eq(table.concat(texts(tree), "|"), "豊かさ|1/2 種類が安定して届いています|+25%")
	-- odd answers: no cargos, no xp, unknown state, no title (ignored)
	for _, a in ipairs({ { title = "豊かさ", state = "ok" }, { title = "豊かさ", state = "x" }, { state = "ok" }, 7 }) do
		answer = a
		R.handlers[card.EV_TICK]()
		local t = R.render({ entityId = 1, gameCtx = {} })
		T.eq(t.w, "BoxLayout")
	end
end)

T.test("GUI update: a TICK every few seconds", function()
	local w = world()
	local fired = {}
	local t = 5000
	api.util.getApplicationTime = function() return t end
	api.gui = {
		fireReactEvent = function(name) fired[#fired + 1] = name end }
	local gs = worker(w)
	gs.guiUpdate(nil, w.state, w.guiState)
	gs.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 1)
	t = t + 4
	gs.guiUpdate(nil, w.state, w.guiState)
	T.eq(#fired, 2)
	T.eq(fired[1], card.EV_TICK)
end)

------------------------------------------------------------------------
-- the AoM window's town growth tab
------------------------------------------------------------------------

T.test("AoM window: a feature line in the growth tab, the steadily delivered cargo in the town table", function()
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	local function trf(_, _, fb) return type(fb) == "table" and fb.ja or tostring(fb) end
	local on = true
	local function snap(prosperity)
		return view.snapshot({ lang = "ja", tr = trf,
			isOn = function(id) if id == "prosperity_xp" then return on end return true end,
			featureName = function(id) return { ja = id, en = id } end,
			towns = { { id = 1, name = "A", level = 12, demands = 4 }, { id = 2, name = "B", level = 11, demands = 3 } },
			prosperity = prosperity, models = {} })
	end
	local function growth(s)
		for _, t in ipairs(s.tabs) do if t.key == "growth" then return t end end
	end
	local function tableOf(t)
		for _, b in ipairs(t.blocks) do if b.kind == "towns" then return b end end
	end
	local function heads(t)
		local out = {}
		for _, c in ipairs(t.columns) do out[#out + 1] = c.key end
		return table.concat(out, ",")
	end
	local s = snap({ towns = { ["1"] = { have = 2, need = 4, mult = 1.25 } } })
	local tb = tableOf(growth(s))
	T.eq(heads(tb), "town,level,cargo,exp")
	T.eq(tb.rows[1].cargo, "2/4 種"); T.eq(tb.rows[1].exp, "×1.25")
	T.eq(tb.rows[2].cargo, nil, "Lv11: no entry"); T.eq(tb.rows[2].exp, "×1.00")
	-- the feature's rows: wording rules (not 本体); its background says why
	local rows = tabs.rowsOf("prosperity_xp")
	T.eq(rows.tab, "growth")
	T.eq(#rows.rows, 1)
	for _, r in ipairs(rows.rows) do T.eq((r.cond.ja .. r.res.ja):find("本体", 1, true), nil) end
	local bg = false
	for _, t in ipairs(tabs.TABS) do
		for _, p in ipairs(t.background or {}) do if p.bg == "G-B1" and p.needs[1] == "prosperity_xp" then bg = true end end
	end
	T.truthy(bg, "G-B1 with the feature")
	-- off: no column
	on = false
	tb = tableOf(growth(snap({ towns = { ["1"] = { have = 2, need = 4, mult = 1.25 } } })))
	T.eq(heads(tb), "town,level")
end)

T.test("texts: no 本体 in the player-facing texts", function()
	for _, t in pairs({ f.name, f.description }) do
		T.eq(t.ja:find("本体", 1, true), nil)
	end
	for _, s in pairs(card.STRINGS) do T.eq(s.ja:find("本体", 1, true), nil) end
end)

------------------------------------------------------------------------
-- review fixes (2026-11-16)
------------------------------------------------------------------------

T.test("review: a month without level or supply keeps the town's history", function()
	local w = world()
	served(w)
	local gs = worker(w)
	for _ = 1, 3 do nextMonth(w, gs) end
	T.eq(slice(w).towns["1"].have, 2)
	local tcu = w.modules["/game_mechanics/towns/town_cargo_util.tl"]
	local get = tcu.getTownCargoState
	tcu.getTownCargoState = function() error("busy") end
	nextMonth(w, gs)
	T.eq(slice(w).towns["1"].have, 2, "level unreadable: kept")
	tcu.getTownCargoState = get
	local tu = w.modules["/game_mechanics/towns/town_util.tl"]
	tu.getCargoSupplyDemands = function() error("busy") end
	nextMonth(w, gs)
	T.eq(slice(w).towns["1"].have, 2, "supply unreadable: kept")
	T.eq(w.logsWith("supply unreadable 2"), 1)
end)

T.test("review: an older save in the same Lua state reads again in its month", function()
	local w = world()
	served(w)
	local gs = worker(w)
	gs.update(nil, w.state, 1)
	local calls = w.supplyCalls
	-- another save of the same month, loaded earlier in that month
	w.state.data = nil
	w.gameTime = w.gameTime - MONTH / 4
	gs.update(nil, w.state, 1)
	T.eq(w.supplyCalls, calls + 2)
	T.eq(slice(w).month, 10)
end)

T.test("review: shares are kept to two decimals", function()
	T.eq(model.shares({ { e(5, 1, 3) } })["5"], 0.33)
end)

T.test("review: the card shows every demanded type, also past the saved list's cap", function()
	local hist = {}
	for i = 1, 20 do hist[tostring(i)] = { 0, 0, 0 } end
	local c = card.build({ tr = tr, entry = { level = 12, have = 0, need = 20, mult = 1, hist = hist, missing = { "1", "2" } }, icons = icon })
	T.eq(#c.cargos, 20)
	T.eq(c.count, "0/20 種類が安定して届いています")
	local w = world()
	local list = {}
	for i = 1, 20 do list[i] = e(100 + i, 0, 10) end
	w.supply[1] = { commercial = list }
	worker(w).update(nil, w.state, 1)
	T.eq(#slice(w).towns["1"].missing, 16, "saved list capped")
end)

T.test("review: prosperity alone on a stopped town sends nothing and carries nothing", function()
	local w = arrivalsWorld(1.5, false)
	w.components[1].TOWN.developmentActive = false
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 0)
	local psx = w.state.data.f.passenger_speed_xp
	T.eq(psx.carry["1"], nil)
end)

T.test("review: a fraction of the prosperity bonus is carried to the next month", function()
	-- 4 arrivals x 5 x 0.1 = 2 exactly; x 0.05 = 1; x 0.07 = 1.4 -> 1 sent, 0.4 carried
	local w = arrivalsWorld(1.07, false)
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 1)
	T.near(w.state.data.f.passenger_speed_xp.carry["1"], 0.4, 1e-6)
end)

------------------------------------------------------------------------
-- D-20261116-65: prosperity without passenger_speed_xp
------------------------------------------------------------------------

-- prosperity_xp alone (passenger_speed_xp not in the script, so off): the
-- arrivals of arrivalsWorld in its month, then the next month
local function runProsperityMonth(w, names)
	local gs = T.worker(names or { "prosperity_xp" }, w, { modules = { "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua" } })
	gs.update(nil, w.state, 1)
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(w.arrivals) })
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
	return gs
end

-- arrivalsWorld's slice as it is after the month's reading: town 1 Lv12
-- with supply, so the reading at the month change keeps it at x1.5
local function prosperityWorld(prosMult)
	local w = arrivalsWorld(prosMult, false)
	w.state.data.f.prosperity_xp.token = "t"
	w.state.data.f.prosperity_xp.month = 10
	return w
end

T.test("speed off, prosperity on: base xp of the arrivals x extra, one send per town", function()
	local w = prosperityWorld(1.5)
	runProsperityMonth(w, { "prosperity_xp" })
	-- 4 arrivals in town x 5 x 0.5
	T.eq(sentTo(w, 1), 10)
	local n = 0
	for _, c in ipairs(w.sent) do if c.name == "_debugAddExperience" then n = n + 1 end end
	T.eq(n, 1, "one command for the town")
	T.eq(w.logsWith("month 10 close (passenger_speed_xp off): bonus xp 10 to 1 towns"), 1)
	T.eq(next(slice(w).cur), nil, "counts closed")
end)

T.test("speed off, prosperity on: tiers (2^tier), factor, carry, a stopped town, a town without bonus", function()
	local w = prosperityWorld(1.25)
	-- town 2: neighbour of 1; a resident of 2 arriving in 1 is tier 1
	w.neighbours(1, 2)
	w.add(201, "TOWN_BUILDING", { town = 2 })
	w.add(6001, "SIM_PERSON", { targetOrAtEntity = 102, lastMoveMode = 2, destinations = T.mock.userdata({ 201, 102, -1 }), lastNonResType = 0 })
	-- arrivals in town 2 (no bonus there): not counted
	w.add(6002, "SIM_PERSON", { targetOrAtEntity = 201, lastMoveMode = 2, destinations = T.mock.userdata({ 101, 201, -1 }), lastNonResType = 0 })
	-- by car: not counted
	w.add(6003, "SIM_PERSON", { targetOrAtEntity = 102, lastMoveMode = 1, destinations = T.mock.userdata({ 101, 102, -1 }), lastNonResType = 0 })
	w.arrivals = { w.arrivals[1], 6001, 6002, 6003 }
	runProsperityMonth(w)
	local cur = nil
	-- (1 x 5 x 1 + 1 x 5 x 2) x 0.25 = 3.75 -> 3 sent, 0.75 carried
	T.eq(sentTo(w, 1), 3)
	T.near(slice(w).carry["1"], 0.75, 1e-6)
	T.eq(slice(w).cur["2"], cur)
	-- a stopped town: nothing sent, nothing carried
	w = prosperityWorld(1.5)
	w.components[1].TOWN.developmentActive = false
	runProsperityMonth(w)
	T.eq(sentTo(w, 1), 0)
	T.eq(slice(w).carry["1"], nil)
end)

T.test("both on: no double count (prosperity keeps no counts), the extras add up in one send", function()
	local w = arrivalsWorld(1.5, "out")
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 40, "x1.5 + x1.5 = x2.0")
	local n = 0
	for _, c in ipairs(w.sent) do if c.name == "_debugAddExperience" then n = n + 1 end end
	T.eq(n, 1)
	local ps = slice(w)
	T.eq(next(ps.cur or {}), nil, "prosperity_xp counted nothing")
	T.eq(w.logsWith("close (passenger_speed_xp off)"), 0)
end)

T.test("prosperity off: passenger_speed_xp as before, prosperity counts nothing", function()
	local w = arrivalsWorld(1.5, "out")
	w.modParams = { prosperity_xp = 1 }
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 20)
	local ps = slice(w)
	T.eq(ps and next(ps.cur or {}), nil)
	-- and prosperity_xp alone but off: no reads of arrivals at all
	w = prosperityWorld(1.5)
	w.modParams = { prosperity_xp = 1 }
	local calls = 0
	local get = api.engine.getComponent
	api.engine.getComponent = function(...) calls = calls + 1 return get(...) end
	runProsperityMonth(w)
	api.engine.getComponent = get
	T.eq(sentTo(w, 1), 0)
	T.eq(calls, 0, "no arrival read")
end)

T.test("speed off: a worker's buffer reaches the state at the month change; another save's buffer is dropped", function()
	local w = prosperityWorld(1.5)
	local gs = T.worker("prosperity_xp", w, { modules = { "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua" } })
	gs.update(nil, w.state, 1)
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(w.arrivals) })
	T.eq(slice(w).cur and slice(w).cur["1"], nil, "buffered, not yet in the state")
	-- another save loaded in the same Lua state: its token differs
	w.state.data.f.prosperity_xp.token = "other"
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
	T.eq(sentTo(w, 1), 0, "the other save's arrivals are not paid")
end)

T.test("speed off: many arrivals flush the buffer before the month ends", function()
	local w = prosperityWorld(1.5)
	local gs = T.worker("prosperity_xp", w, { modules = { "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua" } })
	gs.update(nil, w.state, 1)
	local list = {}
	for i = 1, 200 do list[i] = w.arrivals[(i - 1) % 4 + 1] end
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(list) })
	T.eq(slice(w).cur["1"][1], 200)
end)

------------------------------------------------------------------------
-- review of the decoupling (2026-11-16)
------------------------------------------------------------------------

local ARRIVALS_MOD = { modules = { "hummer_age_of_mobility::/features/passenger_speed_xp/arrivals.lua" } }

-- a transit resident of town 3 arriving at 302 from 301, as of now
local function town3Person(w, i)
	local p = 7000 + i
	w.add(p, "SIM_PERSON", { targetOrAtEntity = 302, lastMoveMode = 2, destinations = T.mock.userdata({ 301, 302, -1 }), lastNonResType = 0 })
	return p
end

T.test("review 2: an arrival event before the month's reading counts the towns of the new reading once it is there", function()
	local w = prosperityWorld(1.5)
	w.add(301, "TOWN_BUILDING", { town = 3 })
	w.add(302, "TOWN_BUILDING", { town = 3 })
	local gs = T.worker("prosperity_xp", w, ARRIVALS_MOD)
	-- month 11 begins; this worker gets arrivals before any update
	w.gameTime = w.gameTime + MONTH
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata({ town3Person(w, 1) }) })
	-- another worker's update reads the towns: now town 3 has the bonus
	local s = w.state.data.f.prosperity_xp
	s.month = 11
	s.towns = { ["3"] = { level = 14, have = 1, need = 1, mult = 1.5, hist = {}, missing = {} } }
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata({ town3Person(w, 2), town3Person(w, 3) }) })
	-- month 12: flushed and closed; the two arrivals after the reading count
	w.gameTime = w.gameTime + MONTH
	gs.update(nil, w.state, 1)
	T.eq(sentTo(w, 3), 5, "2 x 5 x 0.5")
end)

T.test("review 2: after another save's token, the same month's later arrivals still count", function()
	local w = prosperityWorld(1.5)
	local gs = T.worker("prosperity_xp", w, ARRIVALS_MOD)
	gs.update(nil, w.state, 1)
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(w.arrivals) })
	-- another save of the same month: its token differs
	w.state.data.f.prosperity_xp.token = "other"
	local list = {}
	for i = 1, 200 do list[i] = w.arrivals[(i - 1) % 4 + 1] end
	-- this flush sees the other token: the buffer starts over on this save
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(list) })
	T.eq(w.state.data.f.prosperity_xp.cur and w.state.data.f.prosperity_xp.cur["1"], nil)
	gs.handleEvent(nil, w.state, "", "SimPersonSystem", "OnToArriveAtDestination", { entities = T.mock.userdata(list) })
	T.eq(w.state.data.f.prosperity_xp.cur["1"][1], 200, "counted on the new save")
end)

T.test("review 2: counts of a month with passenger_speed_xp off are dropped when it is on at the close: one send", function()
	local w = arrivalsWorld(1.5, "out")
	local s = w.state.data.f.prosperity_xp
	s.token, s.cur = "t", { ["1"] = { 40, 0, 0 } }
	runSpeedMonth(w)
	T.eq(sentTo(w, 1), 40, "passenger_speed_xp's x2.0 only")
	local n = 0
	for _, c in ipairs(w.sent) do if c.name == "_debugAddExperience" then n = n + 1 end end
	T.eq(n, 1)
	T.eq(next(w.state.data.f.prosperity_xp.cur), nil)
end)
