-- aom_window's company records and milestones (company.lua, company_look.lua,
-- company_world.lua): the first express, limited express, super express,
-- 100, 200 and 300 km/h, each once; the records only go up; the same after
-- a sale, a line deleted, a save and a load; never more trains read in one
-- update than the limit; railways only.
local T = ...

local ROOT = "hummer_age_of_mobility::/features/aom_window/"
local company = require(ROOT .. "company.lua")
local MODULES = { ROOT .. "company.lua", ROOT .. "company_look.lua", ROOT .. "company_world.lua" }
local RAIL, ROAD = 1, 0
local STEP = 200
local YEAR = 12 * 1e6

local function near(kmh) return kmh / 3.6 end

------------------------------------------------------------------------
-- the pure part
------------------------------------------------------------------------

local WHO = { model = "a.mdl", name = "A", line = "L" }
local function on(y, m, d) return { y = y, m = m or 1, d = d or 1 } end

local function keysOf(c)
	local out = {}
	for _, k in ipairs(company.ORDER) do
		if c.marks[k] then out[#out + 1] = k .. (c.marks[k].skipped and "(skipped)" or "") end
	end
	return table.concat(out, " ")
end

T.test("kmh: one decimal, a nominal speed a little short of itself counts as reached", function()
	T.eq(company.kmh(83.333), 300.0)
	T.eq(company.kmh(83.33), 300.0)
	T.eq(company.kmh(27.7777), 100.0)
	T.eq(company.kmh(27.7), 99.7)
	T.eq(company.kmh(nil), nil)
	T.eq(company.kmh(0 / 0), nil)
	T.eq(company.kmh(math.huge), nil)
	T.eq(company.kmh("28"), nil)
end)

T.test("clean: nil, empty, half and odd tables, and a table inside itself, give a usable one", function()
	local cyc = { marks = {}, runs = {} }
	cyc.marks.express, cyc.speed = cyc, cyc
	for i, c in pairs({ 1, "x", {}, { speed = 3, service = {}, marks = 5, runs = "x", rated = "y", n = {}, look = 7 },
		{ speed = { kmh = 0 / 0 }, marks = { express = true, nonsense = { kmh = 5 } }, runs = { x = { kmh = 100 }, [7] = 3 } }, cyc, T.mock.userdata({}) }) do
		local got = company.clean(c)
		T.eq(got.speed, nil, "speed " .. i)
		T.eq(next(got.marks), nil, "marks " .. i)
		T.eq(next(got.runs), nil, "runs " .. i)
		T.eq(got.n, 0)
	end
	T.eq(company.clean(nil).n, 0)
	local c = company.clean({ speed = { kmh = 120.5, y = 1930, name = "A", junk = 1, line = {} } })
	T.eq(c.speed.kmh, 120.5); T.eq(c.speed.y, 1930); T.eq(c.speed.name, "A"); T.eq(c.speed.junk, nil); T.eq(c.speed.line, nil)
	-- what was cleaned stays the same when cleaned again
	company.follow(c, 5, 130, WHO, on(1931), 10)
	company.finish(c, { 5 })
	local again = company.clean(company.clean(c))
	T.eq(keysOf(again), "speed100"); T.eq(again.marks.speed100.kmh, 130); T.eq(again.n, 1)
end)

T.test("records: only go up", function()
	local c = company.clean(nil)
	T.eq(company.raise(c, "speed", 90, WHO, on(1920)), true)
	T.eq(company.raise(c, "speed", 90, WHO, on(1921)), false)
	T.eq(company.raise(c, "speed", 80, WHO, on(1922)), false)
	T.eq(company.raise(c, "speed", nil, WHO, on(1922)), false)
	T.eq(c.speed.kmh, 90); T.eq(c.speed.y, 1920)
	T.eq(company.raise(c, "speed", 90.1, WHO, nil), true)
	T.eq(c.speed.y, nil, "no date read")
end)

T.test("the top speed's two stations: only on that record, both or none, replaced whole with it", function()
	local function ends(e) return tostring(e.from) .. ">" .. tostring(e.to) end
	local who = { model = "a.mdl", name = "A", line = "L", from = "P", to = "Q" }
	local c = company.clean(nil)
	company.raise(c, "speed", 90, who, on(1920))
	T.eq(ends(c.speed), "P>Q")
	T.eq(ends(company.clean(company.clean(c)).speed), "P>Q", "saved and loaded")
	company.raise(c, "speed", 80, { from = "X", to = "Y" }, on(1921))
	T.eq(ends(c.speed), "P>Q", "no record, no change")
	company.raise(c, "speed", 91, { line = "M", from = "R", to = "S" }, on(1922))
	T.eq(ends(c.speed), "R>S"); T.eq(c.speed.name, nil)
	company.raise(c, "speed", 92, WHO, on(1923))
	T.eq(ends(c.speed), "nil>nil", "not read: the ones before are not kept")
	-- never on the others, which are made of the same fields
	company.raise(c, "service", 70, who, on(1920))
	company.follow(c, 1, 120, who, on(1950), 1)
	T.eq(ends(c.service), "nil>nil"); T.eq(ends(c.runs["1"]), "nil>nil")
	company.finish(c, { 1 })
	T.eq(ends(c.marks.speed100), "nil>nil")
	company.rate(c, { month = 3, tiers = { express = { kmh = 60, from = "P", to = "Q" } }, top = { kmh = 95, from = "P", to = "Q" } })
	T.eq(c.service.kmh, 95); T.eq(ends(c.service), "nil>nil"); T.eq(ends(c.marks.express), "nil>nil")
	-- a save without them, or with broken ones: the record as it was
	for i, x in ipairs({ {}, { from = "P" }, { to = "Q" }, { from = "", to = "Q" }, { from = "P", to = 5 }, { from = {}, to = true }, { from = T.mock.userdata({}), to = "Q" } }) do
		local got = company.clean({ speed = { kmh = 100, y = 1930, line = "L", from = x.from, to = x.to }, service = { kmh = 5, from = "P", to = "Q" } })
		T.eq(ends(got.speed), "nil>nil", "broken " .. i); T.eq(got.speed.kmh, 100); T.eq(got.speed.line, "L")
		T.eq(ends(got.service), "nil>nil")
	end
end)

T.test("speeds: six kinds, each once; a run from 100 to 287 gives the 200 only, the 100 passed over on the same day", function()
	local c = company.clean(nil)
	for i, v in ipairs({ 100, 200, 287 }) do company.follow(c, 1, v, WHO, on(1981, 5, i), i) end
	local keys = company.finish(c, { 1 })
	T.eq(table.concat(keys, ","), "speed200")
	T.eq(keysOf(c), "speed100(skipped) speed200")
	T.eq(c.marks.speed200.kmh, 287); T.eq(c.marks.speed200.d, 3, "the day of the best")
	T.eq(c.marks.speed100.d, 3)
	company.follow(c, 1, 250, WHO, on(1982), 9)
	T.eq(next(c.runs), nil, "nothing left to decide under 300")
	company.follow(c, 1, 300, WHO, on(1983), 9)
	T.eq(table.concat(company.finish(c, { 1 }), ","), "speed300")
	company.follow(c, 1, 320, WHO, on(1984), 9)
	T.eq(#company.finish(c, { 1 }), 0)
	T.eq(c.marks.speed300.y, 1983)
end)

T.test("speeds: two runs over in one update, the faster first; the other has nothing left", function()
	local c = company.clean(nil)
	company.follow(c, 1, 120, WHO, on(1950), 1)
	company.follow(c, 2, 210, WHO, on(1951), 1)
	T.eq(table.concat(company.finish(c, { 1, 2 }), ","), "speed200")
	T.eq(keysOf(c), "speed100(skipped) speed200")
	T.eq(next(c.runs), nil)
end)

T.test("runs: the slower one decided first leaves the faster its own", function()
	local c = company.clean(nil)
	company.follow(c, 1, 120, WHO, on(1950), 1)
	company.follow(c, 2, 210, WHO, on(1951), 1)
	T.eq(table.concat(company.finish(c, { 1 }), ","), "speed100")
	T.truthy(c.runs["2"])
	T.eq(table.concat(company.finish(c, { 2 }), ","), "speed200")
	T.eq(keysOf(c), "speed100 speed200")
end)

T.test("runs: no more than MAX_RUNS kept, the fastest ones", function()
	local c = company.clean(nil)
	for i = 1, 40 do company.follow(c, i, 100 + i, WHO, on(1950), 1) end
	local n = 0
	for _ in pairs(c.runs) do n = n + 1 end
	T.eq(n, company.MAX_RUNS)
	T.truthy(c.runs["40"]); T.eq(c.runs["1"], nil)
	T.eq(company.follow(c, 99, 101, WHO, on(1950), 1), false)
end)

local function news(month, tiers, top)
	local n = { month = month, y = 1900 + month, m = 1, d = 1, tiers = {}, top = top and { kmh = top } or nil }
	for k, v in pairs(tiers) do n.tiers[k] = { kmh = v, line = k, name = "T" } end
	return n
end

T.test("tiers: express, limited, super, each once; the first rating a limited one passes the express over", function()
	local c = company.clean(nil)
	T.eq(company.rate(c, news(8, { express = 60 }, 60)), "express")
	T.eq(company.rate(c, news(8, { limited = 80 }, 80)), nil, "the same month is taken in once")
	T.eq(company.rate(c, news(9, { express = 61 }, 61)), nil)
	T.eq(company.rate(c, news(37, { express = 60, limited = 84.2 }, 84.2)), "limited")
	T.eq(company.rate(c, news(93, { super = 163, limited = 90 }, 163)), "super")
	T.eq(keysOf(c), "express limited super")
	T.eq(c.marks.limited.kmh, 84.2); T.eq(c.marks.limited.line, "limited"); T.eq(c.marks.limited.y, 1937)
	local d = company.clean(nil)
	T.eq(company.rate(d, news(40, { express = 60, limited = 90 }, 95)), "limited")
	T.eq(keysOf(d), "express(skipped) limited")
	T.eq(d.marks.express.y, 1940)
	T.eq(d.service.kmh, 95)
	T.eq(company.rate(d, news(41, { express = 60 }, 60)), nil, "a passed over one never comes")
	T.eq(d.service.kmh, 95, "only up")
end)

T.test("tiers: nil and odd news change nothing", function()
	local c = company.clean(nil)
	for _, n in pairs({ 1, "x", {}, { month = "x" }, { month = 0 / 0 } }) do
		local key, changed = company.rate(c, n)
		T.eq(key, nil); T.eq(changed, false)
	end
	T.eq(select(2, company.rate(c, nil)), false)
	T.eq(select(2, company.rate(c, { month = 3, tiers = 5, top = "x" })), true)
	T.eq(keysOf(c), ""); T.eq(c.service, nil)
end)

T.test("editions: by day, a tier before a speed on one day; passed over ones left out; no tiers with express fares off", function()
	local c = company.clean(nil)
	company.follow(c, 1, 203, WHO, on(1964, 10, 1), 1)
	company.finish(c, { 1 })
	company.rate(c, { month = 1, y = 1964, m = 10, d = 1, tiers = { limited = { kmh = 95 } } })
	company.follow(c, 1, 301, WHO, on(1950), 1)
	company.finish(c, { 1 })
	local function list(tiers)
		local out = {}
		for _, e in ipairs(company.editions(c, tiers)) do out[#out + 1] = e.key end
		return table.concat(out, " ")
	end
	T.eq(list(true), "speed300 limited speed200")
	T.eq(list(false), "speed300 speed200")
	T.eq(#company.editions(company.clean(nil), true), 0)
end)

T.test("past: the last three before it, the oldest first, passed over ones too; the same whatever comes later", function()
	local c = company.clean(nil)
	company.rate(c, news(8, { express = 58 }))
	company.follow(c, 1, 100, WHO, on(1926), 1); company.finish(c, { 1 })
	company.follow(c, 1, 210, WHO, on(1930), 1); company.finish(c, { 1 })
	company.follow(c, 1, 310, WHO, on(1931), 1); company.finish(c, { 1 })
	company.rate(c, news(37, { limited = 84 }))
	local function list()
		local out = {}
		for _, e in ipairs(company.past(c, "limited", 3)) do out[#out + 1] = e.key end
		return table.concat(out, " ")
	end
	T.eq(list(), "speed100 speed200 speed300")
	company.rate(c, news(93, { super = 160 }))
	T.eq(list(), "speed100 speed200 speed300")
	local d = company.clean(nil)
	company.rate(d, news(37, { limited = 84 }))
	T.eq(#company.past(d, "limited", 3), 1); T.eq(company.past(d, "limited", 3)[1].key, "express")
	T.eq(#company.past(d, "super", 3), 0)
end)

------------------------------------------------------------------------
-- the game script
------------------------------------------------------------------------

-- the models: top speed in m/s, engine or not
local MODELS = {
	[1] = { file = "loco100.mdl", top = 27.7777, engine = true, name = "Loco 100" },
	[2] = { file = "loco300.mdl", top = 83.333, engine = true, name = "Loco 300" },
	[3] = { file = "coach.mdl", top = 90, name = "Coach" },
	[4] = { file = "nospeed.mdl", name = "No speed" },
	[5] = { file = "slow.mdl", top = near(60), name = "Slow wagon" },
}

local function world(raw)
	local w = T.mock.world()
	api.util.getDefaultYearDuration = function() return YEAR end
	w.modParams = raw or {}
	w.gameTime, w.year = STEP, 1950
	w.speeds, w.reads, w.asked, w.trains = {}, 0, 0, {}
	api.type.enum.Carrier = { ROAD = ROAD, RAIL = RAIL, TRAM = 2, AIR = 3, WATER = 4, OTHER = 5 }
	api.type.enum.TransportVehicleState = { IN_DEPOT = 0, EN_ROUTE = 1, AT_TERMINAL = 2, GOING_TO_DEPOT = 3 }
	api.engine.util.getCalendarDate = function(ms) return { year = w.year, month = 4, day = 1 + math.floor(ms / (YEAR / 365.25)) % 28 } end
	api.engine.util.vehicle = {
		getVehiclesByCarrier = function(c)
			w.listed = (w.listed or 0) + 1
			local out = {}
			for id, carrier in pairs(w.trains) do if carrier == c then out[#out + 1] = id end end
			table.sort(out)
			return T.mock.userdata(out)
		end,
		getSpeed = function(id)
			w.asked = w.asked + 1
			local v = w.speeds[id]
			return type(v) == "function" and v(w.gameTime) or v or 0
		end,
	}
	local get = api.engine.getComponent
	api.engine.getComponent = function(e, t)
		if t == "TRANSPORT_VEHICLE" then w.reads = w.reads + 1 end
		return get(e, t)
	end
	local function rep(list, one)
		return {
			find = function(n) for i, m in pairs(list) do if m.file == n then return i end end return -1 end,
			getName = function(i) return list[i].file end,
			get = function(i) return one(list[i]) end,
		}
	end
	api.res.modelRep = rep(MODELS, function(m)
		return { metadata = { description = { name = m.name, icon3d = m.file .. ".tga" },
			landVehicle = { topSpeed = m.top, engines = T.mock.userdata(m.engine and { {} } or {}) } } }
	end)
	api.res.multipleUnitRep = rep({ [9] = { file = "tgv.mu", name = "TGV set" } }, function(m) return { name = m.name } end)
	return w
end

local function addTrain(w, id, models, opts)
	opts = opts or {}
	local parts = {}
	for i, m in ipairs(models) do parts[i] = { part = { modelId = m } } end
	local tv = { carrier = opts.carrier or RAIL, state = opts.state or 1, line = opts.line or -1,
		transportVehicleConfig = { vehicles = T.mock.userdata(parts), muFileNames = T.mock.userdata({ opts.mu or "" }) } }
	w.add(id, "TRANSPORT_VEHICLE", tv)
	w.add(id, "PLAYER_OWNED", { player = opts.player or 99 })
	w.trains[id] = opts.carrier or RAIL
	return tv
end

local function sell(w, id)
	w.components[id], w.entities[id], w.trains[id], w.speeds[id] = nil, nil, nil, nil
end

-- several workers taking the updates in turn, as the engine has them
local function workers(w, n)
	local list = {}
	for i = 1, n or 1 do
		list[i] = T.worker("aom_window", w, { modules = MODULES })
	end
	local at = 0
	return function(times)
		for _ = 1, times or 1 do
			w.gameTime = w.gameTime + STEP
			at = at % #list + 1
			list[at].update(nil, w.state, 1)
		end
	end
end

local function saved(w) return w.state.data.f.aom_window.company or {} end

local function marksOf(w) return keysOf(company.clean(saved(w))) end

-- a run: up to kmh in steps, held (it does not stop here)
local function run(w, id, step, kmh, ups)
	for i = 1, ups or 10 do w.speeds[id] = near(kmh * i / (ups or 10)); step() end
	w.speeds[id] = near(kmh); step(3)
end

T.test("a train at exactly its 100.0 stops: one milestone, and the record; more runs add nothing", function()
	for _, n in ipairs({ 1, 3 }) do
		local w = world()
		addTrain(w, 10, { 1, 3 }, { line = 500 })
		w.add(500, "LINE", {})
		local step = workers(w, n)
		step(n)
		run(w, 10, step, 100)
		T.eq(marksOf(w), "", "still running")
		T.eq(saved(w).speed.kmh, 100, "the record at once")
		T.truthy(saved(w).runs["10"], "the run is in the save")
		w.speeds[10] = 0; step()
		T.eq(marksOf(w), "speed100")
		local m = saved(w).marks.speed100
		T.eq(m.kmh, 100); T.eq(m.name, "Loco 100"); T.eq(m.model, "loco100.mdl"); T.eq(m.line, "e500"); T.eq(m.y, 1950)
		T.eq(next(saved(w).runs), nil)
		w.year = 1960
		run(w, 10, step, 100); w.speeds[10] = 0; step(n)
		T.eq(saved(w).marks.speed100.y, 1950); T.eq(saved(w).speed.y, 1950)
		T.eq(w.logsWith("milestone speed100"), 1)
	end
end)

T.test("a train at exactly its 300.0, read at every update or every seventh: the 300 only", function()
	for _, every in ipairs({ 1, 7 }) do
		local w = world()
		addTrain(w, 10, { 2 })
		local step = workers(w, 1)
		for i = 1, 70 do
			w.speeds[10] = near(math.min(300, i * 5))
			if i % every == 0 then step() else w.gameTime = w.gameTime + STEP end
		end
		w.speeds[10] = 0; step()
		T.eq(marksOf(w), "speed100(skipped) speed200(skipped) speed300", "every " .. every)
		T.eq(saved(w).marks.speed300.line, nil, "on no line")
	end
end)

T.test("another train raises the record while one is followed: one milestone in all", function()
	local w = world()
	addTrain(w, 10, { 1 }); addTrain(w, 11, { 1 })
	local step = workers(w, 2)
	w.speeds[10] = near(60); step(2)
	w.speeds[11] = near(100); step(2)
	T.eq(saved(w).speed.kmh, 100)
	w.speeds[10] = near(100); step(2)
	w.speeds[11] = 0; step(2)
	T.eq(marksOf(w), "speed100")
	w.speeds[10] = 0; step(2)
	T.eq(w.logsWith("milestone speed"), 1)
	T.eq(next(saved(w).runs), nil)
end)

T.test("sold before it stops, or in a depot, or unreadable: decided with what it had", function()
	for _, how in ipairs({ "sold", "depot", "unreadable" }) do
		local w = world()
		local tv = addTrain(w, 10, { 1 })
		local step = workers(w, 2)
		run(w, 10, step, 100)
		T.eq(marksOf(w), "")
		if how == "sold" then sell(w, 10) elseif how == "depot" then tv.state = 0 else w.speeds[10] = function() error("no") end end
		step(51)
		T.eq(marksOf(w), "speed100", how)
	end
end)

T.test("a run of 60 days without a stop is decided", function()
	local w = world()
	addTrain(w, 10, { 1 })
	local step = workers(w, 1)
	run(w, 10, step, 100)
	w.gameTime = w.gameTime + 59 * YEAR / 365.25; step()
	T.eq(marksOf(w), "")
	w.gameTime = w.gameTime + YEAR / 365.25; step()
	T.eq(marksOf(w), "speed100")
end)

T.test("saved in the middle of a run: loaded, it goes on to one milestone; with the train gone, what was kept decides", function()
	for _, gone in ipairs({ false, true }) do
		local w = world()
		addTrain(w, 10, { 2 })
		local step = workers(w, 2)
		run(w, 10, step, 210)
		local data = w.state:get()
		local w2 = world()
		w2.gameTime = w.gameTime
		w2.state.data = data
		if not gone then addTrain(w2, 10, { 2 }) end
		local step2 = workers(w2, 2)
		if not gone then
			w2.speeds[10] = near(230); step2(2)
			w2.speeds[10] = 0
		end
		step2(2)
		T.eq(marksOf(w2), "speed100(skipped) speed200", tostring(gone))
		T.eq(saved(w2).marks.speed200.kmh, gone and 210 or 230)
		T.eq(saved(w2).marks.speed200.name, "Loco 300")
	end
end)

T.test("sold, its line deleted, saved and loaded: records and milestones as they were", function()
	local w = world()
	addTrain(w, 10, { 1 }, { line = 500 })
	w.add(500, "LINE", {})
	local step = workers(w, 2)
	run(w, 10, step, 100); w.speeds[10] = 0; step(2)
	local function told(x)
		local c = company.clean(saved(x))
		local s, m = c.speed, c.marks.speed100
		return table.concat({ s.kmh, s.y, s.m, s.d, s.line, s.model, s.name, m.kmh, m.y, m.m, m.d, m.line, m.model, m.name, m.n }, "|")
	end
	local before = told(w)
	sell(w, 10); w.components[500], w.entities[500] = nil, nil
	w.year = 1960; step(120)
	T.eq(told(w), before)
	local w2 = world()
	w2.state.data = w.state:get()
	workers(w2, 2)(120)
	T.eq(told(w2), before)
end)

T.test("a broken table in the save: no error, the records start again", function()
	for _, bad in ipairs({ 5, "x", { speed = "x", marks = { speed100 = 1 }, runs = { a = 1, ["10"] = {} }, look = { at = {} } } }) do
		local w = world()
		addTrain(w, 10, { 1 })
		workers(w, 1)(1)
		w.state.data.f.aom_window.company = bad
		local step = workers(w, 1)
		run(w, 10, step, 100); w.speeds[10] = 0; step()
		T.eq(marksOf(w), "speed100")
	end
	-- an unreadable state: nothing written
	local w = world()
	addTrain(w, 10, { 1 })
	w.state.get = function() error("no") end
	w.speeds[10] = near(100)
	workers(w, 1)(5)
	T.eq(w.state.sets, 0)
end)

T.test("candidates: only trains whose top speed is above the record are read on; none left, nothing read", function()
	local w = world()
	addTrain(w, 10, { 1 }); addTrain(w, 11, { 1, 5 }); addTrain(w, 12, { 4 })
	local step = workers(w, 1)
	run(w, 10, step, 100); w.speeds[10] = 0; w.speeds[11] = near(60); step(2)
	w.reads, w.asked = 0, 0
	step(20)
	T.eq(w.reads, 0, "11 is slower than the record, 12 has no top speed, 10 is at its own")
	T.eq(w.asked, 0)
	-- a faster train comes: read again
	addTrain(w, 13, { 2 })
	step(51)
	T.truthy(w.reads > 0)
end)

T.test("no candidate, none followed, no run: the save is read only now and then", function()
	local look = require(ROOT .. "company_look.lua")
	local w = world()
	for id = 1, 200 do addTrain(w, id, { 5 }); w.speeds[id] = near(60) end
	look._resetForTests()
	local c, gets = company.clean({ speed = { kmh = 200 } }), 0
	local function get() gets = gets + 1; return c end
	local function looks(n) for _ = 1, n do w.gameTime = w.gameTime + STEP; look.look(w.gameTime, get) end end
	looks(20)
	gets = 0
	looks(1000)
	T.truthy(gets <= 1000 * STEP / look.IDLE_MS + 1, "asked " .. gets .. " times")
	T.truthy(gets > 0, "but a run another worker put there is found")
	-- one there now: read at every update from the next such look on
	c.runs["7"], w.speeds[7] = { kmh = 150, since = w.gameTime }, 0
	looks(look.IDLE_MS / STEP)
	T.eq(next(c.runs), nil, "found, and decided: its train stands")
	T.eq(keysOf(c), "speed100")
	look._resetForTests()
end)

T.test("a run in the save keeps the reading at every update until it is decided, though its train is newer than this worker's list", function()
	local look = require(ROOT .. "company_look.lua")
	local w = world()
	look._resetForTests()
	local c = company.clean({ speed = { kmh = 200 } })
	local got = 0
	local function looks(ms)
		for _ = 1, ms / STEP do
			w.gameTime = w.gameTime + STEP
			look.look(w.gameTime, function() got = got + 1 return c end)
		end
	end
	-- a record another worker raises in between two listings: the save is
	-- read next halfway between two listings as well
	c.speed.kmh = 1
	addTrain(w, 8, { 5 })
	looks(5000)
	c.speed.kmh = 200
	looks(look.IDLE_MS - 3000)
	T.truthy(got <= 27, "resting since: " .. got)
	-- bought after the last listing, followed by another worker
	addTrain(w, 7, { 5 })
	c.runs["7"], w.speeds[7] = { kmh = 100, since = w.gameTime }, near(90)
	looks(3200)
	w.speeds[7] = near(140); looks(STEP)
	T.eq(c.runs["7"].kmh, 140, "one update at its best is enough")
	w.speeds[7] = near(130); looks(1000)
	w.speeds[7] = 0; looks(STEP)
	T.eq(keysOf(c), "speed100", "decided at the stop")
	T.eq(c.marks.speed100.kmh, 140)
	look._resetForTests()
end)

T.test("a train replaced by a faster one is read again within five minutes, whatever is thinned out", function()
	for _, n in ipairs({ 1, 20 }) do
		local w = world()
		for id = 10, 40 do addTrain(w, id, { 5 }); w.speeds[id] = near(60) end
		addTrain(w, 9, { 1 })
		local step = workers(w, n)
		run(w, 9, step, 100, 40); w.speeds[9] = 0; step(20)
		-- (the first one read was followed: the record was under its top speed)
		for id = 10, 40 do w.speeds[id] = 0 end
		step(100)
		for id = 10, 40 do w.speeds[id] = near(60) end
		w.reads = 0
		step(100)
		T.eq(w.reads, 0, "nothing to read")
		addTrain(w, 20, { 2 }); w.speeds[20] = near(150)
		local LIMIT, from = 5 * 60 * 1000, w.gameTime
		while saved(w).speed.kmh < 150 and w.gameTime - from < 2 * LIMIT do step() end
		T.truthy(w.gameTime - from <= LIMIT + STEP, n .. " workers: " .. (w.gameTime - from) / 1000 .. " s")
	end
end)

T.test("the clock over 60 s on (a load in the same worker): everything known is read afresh at once", function()
	local w = world()
	addTrain(w, 10, { 1 }); addTrain(w, 11, { 5 })
	local step = workers(w, 1)
	run(w, 10, step, 100); w.speeds[10], w.speeds[11] = 0, near(60); step(10)
	addTrain(w, 11, { 2 }); w.speeds[11] = near(250)
	w.gameTime = w.gameTime + 59 * 1000; step()
	T.eq(saved(w).speed.kmh, 100, "a pause between two updates of a worker is no load")
	w.gameTime = w.gameTime + 61 * 1000; step()
	T.eq(saved(w).speed.kmh, 250)
end)

T.test("a followed train is read until it stops, also once the record is over its top speed", function()
	local w = world()
	addTrain(w, 10, { 1 }); addTrain(w, 11, { 2 })
	local step = workers(w, 1)
	w.speeds[10] = near(60); step(2)
	w.speeds[11] = near(150); step(5)
	w.speeds[10] = near(100); step(2)
	w.speeds[10] = 0; step(2)
	T.eq(marksOf(w), "speed100")
	T.eq(saved(w).marks.speed100.name, "Loco 100", "11 is still on its way")
end)

T.test("a train's top speed: its slowest part's, times its own scale over 1", function()
	local cw = require(ROOT .. "company_world.lua")
	local w = world()
	addTrain(w, 1, { 2, 3, 5 }); addTrain(w, 2, { 5, 2 }); addTrain(w, 3, { 2, 4 })
	T.near(cw.train(1).top, near(60), 1e-6); T.near(cw.train(2).top, near(60), 1e-6)
	T.eq(cw.train(3).top, nil, "a part without one")
	for scale, want in pairs({ [1.5] = 90, [0.5] = 60, [1] = 60 }) do
		addTrain(w, 4, { 5 }).modifiers = { topSpeedScale = scale }
		T.near(cw.train(4).top, near(want), 1e-6)
	end
end)

T.test("the figures: the write counted in, and set to zero by the test event for a new measurement", function()
	local look, perf = require(ROOT .. "company_look.lua"), require "hummer_age_of_mobility::/core/perf.lua"
	local w = world()
	addTrain(w, 1, { 2 }); w.speeds[1] = near(50)
	local real, clock = perf.now, 0
	perf.now = function() return clock end
	look._resetForTests()
	local c = company.clean(nil)
	local function get() clock = clock + 1000; return c end
	local ok, err = pcall(function()
		look.look(200, get); look.wrote(4000)
		look.look(400, get); look.wrote(0)
		look.look(200 + look.FIGURES_MS, get)
		T.eq(c.look.maxMs, 5, "1 ms of reading, 4 of writing")
		T.eq(c.look.looks, 3); T.near(c.look.meanMs, 7 / 3, 1e-9)
		look.wrote(9000)
		look.zero(c, 11000)
		look.look(11200, get)
		T.eq(c.look.maxMs, 1, "the 9 ms were before"); T.eq(c.look.looks, 1)
	end)
	perf.now = real
	look._resetForTests()
	T.truthy(ok, err)
end)

T.test("the figures through the game script: the time the state's write takes is in them", function()
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local w = world()
	addTrain(w, 1, { 2 }); w.speeds[1] = near(50)
	local real, clock = perf.now, 0
	perf.now = function() return clock end
	local set = w.state.set
	w.state.set = function(...) clock = clock + 7000; return set(...) end
	local ok, err = pcall(function() workers(w, 1)(60) end)
	perf.now = real
	T.truthy(ok, err)
	T.truthy(saved(w).look.maxMs >= 7, "longest " .. tostring(saved(w).look.maxMs))
end)

T.test("no train at all: the state is not written again and again", function()
	local w = world()
	local step = workers(w, 1)
	step(10)
	local sets = w.state.sets
	step(200)
	T.eq(w.state.sets, sets)
	T.eq(w.reads, 0)
end)

T.test("paused: the same game time is not read twice", function()
	local w = world()
	addTrain(w, 10, { 2 })
	local s = T.worker("aom_window", w, { modules = MODULES })
	s.update(nil, w.state, 1)
	local reads = w.reads
	for _ = 1, 5 do s.update(nil, w.state, 1) end
	T.eq(w.reads, reads)
end)

T.test("many trains, all of them candidates and running: never more than the limit in one update, and every one is read", function()
	local w = world()
	for id = 1, 120 do
		addTrain(w, id, { 2 })
		w.speeds[id] = near(50 + id / 10)
	end
	local step = workers(w, 4)
	local look = require(ROOT .. "company_look.lua")
	local seen, get = {}, api.engine.util.vehicle.getSpeed
	api.engine.util.vehicle.getSpeed = function(id) seen[id] = true; return get(id) end
	for _ = 1, 200 do
		w.reads, w.asked = 0, 0
		step()
		T.truthy(w.reads <= look.PER_LOOK, "read " .. w.reads)
		T.truthy(w.asked <= look.PER_LOOK)
	end
	for id = 1, 120 do T.truthy(seen[id], "train " .. id .. " never read") end
	-- the runs in the save count in the limit too
	for id = 1, 120 do w.speeds[id] = near(150 + id / 10) end
	for _ = 1, 100 do
		w.reads = 0
		step()
		T.truthy(w.reads <= look.PER_LOOK, "read " .. w.reads)
	end
	for id = 1, 120 do w.speeds[id] = 0 end
	step(10)
	T.eq(marksOf(w), "speed100")
end)

T.test("20 candidates or fewer are all read at every update", function()
	local w = world()
	for id = 1, 20 do addTrain(w, id, { 2 }); w.speeds[id] = near(50) end
	local step = workers(w, 2)
	step(2)
	w.reads = 0
	step(10)
	T.eq(w.reads, 200)
end)

-- a line of these station groups; the train on it on its way to stop index
-- (from 0), its last departures at each stop
local function onLine(w, id, line, groups, index, departures)
	local stops = {}
	for i, g in ipairs(groups) do
		stops[i] = { stationGroup = g }
		w.add(g, "STATION_GROUP", {})
	end
	w.add(line, "LINE", { stops = T.mock.userdata(stops) })
	local tv = addTrain(w, id, { 2 }, { line = line })
	tv.stopIndex, tv.lineStopDepartures = index, T.mock.userdata(departures)
	return tv
end

T.test("a record's two stations: the stop just left and the next one, round the end of the line too; the names of then", function()
	for _, c in ipairs({
		{ 1, { 900, 500, 700 }, "e601>e602" }, { 2, { 100, 500, 0 }, "e602>e603" },
		{ 0, { 100, 500, 700 }, "e603>e601", "the first stop: from the last" },
		-- the first lap: the stops ahead not left yet
		{ 1, { 100, 0, 0 }, "e601>e602" },
	}) do
		local w = world()
		local tv = onLine(w, 10, 500, { 601, 602, 603 }, c[1], c[2])
		local step = workers(w, 2)
		run(w, 10, step, 100)
		local s = saved(w).speed
		T.eq(tostring(s.from) .. ">" .. tostring(s.to), c[3], c[4]); T.eq(s.line, "e500")
		T.eq(saved(w).runs["10"].from, nil); T.eq(saved(w).runs["10"].to, nil)
		-- stopped, sold, the line and its stations gone, saved and loaded
		w.speeds[10] = 0; step(2)
		T.eq(saved(w).marks.speed100.from, nil)
		sell(w, 10)
		for _, e in ipairs({ 500, 601, 602, 603 }) do w.components[e], w.entities[e] = nil, nil end
		step(60)
		local w2 = world()
		w2.state.data = w.state:get()
		workers(w2, 2)(60)
		s = saved(w2).speed
		T.eq(tostring(s.from) .. ">" .. tostring(s.to), c[3])
	end
	-- two stops at one station, one after the other: shown as they are
	local w = world()
	onLine(w, 10, 500, { 601, 601 }, 1, { 100, 0 })
	run(w, 10, workers(w, 1), 100)
	T.eq(saved(w).speed.from, "e601"); T.eq(saved(w).speed.to, "e601")
end)

T.test("a record without its two stations when they cannot be told, and none of an older record's left", function()
	local G = { 601, 602, 603 }
	local cases = {
		["on no line"] = function(w, tv) tv.line = -1 end,
		["the line gone"] = function(w) w.components[500], w.entities[500] = nil, nil end,
		["one stop"] = function(w, tv) w.add(500, "LINE", { stops = T.mock.userdata({ { stationGroup = 601 } }) }); tv.stopIndex, tv.lineStopDepartures = 0, { 5 } end,
		["no stops"] = function(w) w.add(500, "LINE", {}) end,
		["index over the end"] = function(w, tv) tv.stopIndex = 3 end,
		["index under 0"] = function(w, tv) tv.stopIndex = -1 end,
		["index no whole number"] = function(w, tv) tv.stopIndex = 0.5 end,
		["no index"] = function(w, tv) tv.stopIndex = nil end,
		["an odd index"] = function(w, tv) tv.stopIndex = T.mock.userdata({}) end,
		["no departures"] = function(w, tv) tv.lineStopDepartures = nil end,
		["just out of the depot"] = function(w, tv) tv.lineStopDepartures = { 0, 0, 0 } end,
		["the stop before not left"] = function(w, tv) tv.lineStopDepartures = { 0, 0, 700 } end,
		["a stop skipped, an old departure there"] = function(w, tv) tv.lineStopDepartures = { 200, 100, 700 } end,
		["fewer departures than stops"] = function(w, tv) tv.lineStopDepartures = { 700, 100 } end,
		["more departures than stops"] = function(w, tv) tv.lineStopDepartures = { 700, 100, 200, 0 } end,
		["a departure unreadable"] = function(w, tv) tv.lineStopDepartures = { 700, "x", 100 } end,
		["no station group"] = function(w, tv) w.add(500, "LINE", { stops = { { stationGroup = 601 }, { stationGroup = -1 }, {} } }) end,
		["a station gone"] = function(w) w.components[602], w.entities[602] = nil, nil end,
		["a name unreadable"] = function(w)
			local name = api.engine.util.getEntityName
			api.engine.util.getEntityName = function(e) if e == 602 then error("no") end return name(e) end
		end,
		["an empty name"] = function(w)
			local name = api.engine.util.getEntityName
			api.engine.util.getEntityName = function(e) return e == 601 and "" or name(e) end
		end,
	}
	for what, change in pairs(cases) do
		local w = world()
		local tv = onLine(w, 10, 500, G, 1, { 700, 100, 200 })
		local step = workers(w, 1)
		w.speeds[10] = near(50); step(2)
		T.eq(saved(w).speed.from, "e601", what .. ": told before"); T.eq(saved(w).speed.to, "e602")
		change(w, tv)
		w.speeds[10] = near(90); step(2)
		local s = saved(w).speed
		T.eq(s.kmh, 90, what); T.eq(s.from, nil, what); T.eq(s.to, nil, what)
	end
end)

T.test("the stops are read only when the record goes up", function()
	local w = world()
	onLine(w, 10, 500, { 601, 602 }, 1, { 700, 100 })
	local asked, get = 0, api.engine.getComponent
	-- (a line's name asks for the component too, on a run kept: the stops
	-- and the stations' names are what is counted)
	w.components[500].LINE = setmetatable({}, { __index = function(_, k) if k == "stops" then asked = asked + 1 return { { stationGroup = 601 }, { stationGroup = 602 } } end end })
	api.engine.getComponent = function(e, t) if t == "STATION_GROUP" then asked = asked + 1 end return get(e, t) end
	local step = workers(w, 1)
	w.speeds[10] = near(90); step()
	T.eq(asked, 3, "the stops once, two stations"); T.eq(saved(w).speed.to, "e602")
	asked = 0
	-- the same speed, slower, stopped, on its way again
	step(20)
	for _, v in ipairs({ 80, 0, 60, 90 }) do w.speeds[10] = near(v); step(10) end
	T.eq(asked, 0)
	-- a run kept without a record: another train holds that
	addTrain(w, 11, { 2 }); w.speeds[11] = near(200); step(51)
	T.eq(saved(w).speed.kmh, 200)
	asked = 0
	w.speeds[10] = near(150); step(5)
	T.eq(saved(w).runs["10"].kmh, 150); T.eq(asked, 0)
end)

T.test("buses, trams, ships and aircraft move nothing, nor another company's train", function()
	local w = world()
	for i, carrier in ipairs({ ROAD, 2, 3, 4 }) do addTrain(w, i, { 2 }, { carrier = carrier }); w.speeds[i] = near(250) end
	addTrain(w, 9, { 2 }, { player = 7 }); w.speeds[9] = near(250)
	local step = workers(w, 1)
	step(20)
	for i = 1, 9 do w.speeds[i] = 0 end
	step(5)
	T.eq(marksOf(w), ""); T.eq(saved(w).speed, nil)
end)

T.test("a build without getSpeed: MOVE_PATH's speed; without the list: nothing, no error", function()
	local w = world()
	addTrain(w, 10, { 1 })
	api.engine.util.vehicle.getSpeed = nil
	w.add(10, "MOVE_PATH", { dyn = { speed = near(100) } })
	local step = workers(w, 1)
	step(2)
	T.eq(saved(w).speed.kmh, 100)
	local w2 = world()
	addTrain(w2, 10, { 1 })
	api.engine.util.vehicle = nil
	workers(w2, 1)(3)
	T.eq(saved(w2).speed, nil)
end)

T.test("what stands for a train: the multiple unit's name and first car, else the locomotive, wherever it is", function()
	local cw = require(ROOT .. "company_world.lua")
	local w = world()
	addTrain(w, 1, { 3, 2 }, { mu = "tgv.mu" })
	addTrain(w, 2, { 3, 3, 2 }); addTrain(w, 3, { 1, 3, 2 }); addTrain(w, 4, { 3, 5 })
	addTrain(w, 5, {})
	local l = cw.train(1).look()
	T.eq(l.model, "coach.mdl"); T.eq(l.mu, "tgv.mu"); T.eq(l.name, "TGV set")
	T.eq(cw.train(2).look().model, "loco300.mdl")
	T.eq(cw.train(3).look().model, "loco100.mdl")
	T.eq(cw.train(4).look().model, "coach.mdl")
	T.eq(cw.train(5).look().model, nil)
	-- the make-up most have; the first read of two as many
	T.eq(cw.usual({ 3, 2, 2 }).name, "Loco 300")
	T.eq(cw.usual({ 3, 2 }).name, "Loco 100")
	T.eq(cw.usual({}).name, nil); T.eq(cw.usual({ 77 }).name, nil)
	-- no multiple unit's name, however the game says so: the locomotive
	for _, files in ipairs({ {}, { "" }, false }) do
		local tv = addTrain(w, 6, { 3, 2 })
		tv.transportVehicleConfig.vehicleGroups = T.mock.userdata({ 1, 1 })
		tv.transportVehicleConfig.muFileNames = files and T.mock.userdata(files) or nil
		local x = cw.train(6).look()
		T.eq(x.mu, nil); T.eq(x.model, "loco300.mdl"); T.eq(x.name, "Loco 300")
	end
	-- fewer names than groups: the first group's is the train's
	local tv = addTrain(w, 6, { 3, 2, 3, 5 })
	tv.transportVehicleConfig.vehicleGroups = T.mock.userdata({ 3, 1 })
	tv.transportVehicleConfig.muFileNames = T.mock.userdata({ "tgv.mu" })
	T.eq(cw.train(6).look().name, "TGV set"); T.eq(cw.train(6).look().model, "coach.mdl")
	-- the name now, the kept one when the files are gone; the picture
	T.eq(cw.nameOf({ model = "loco100.mdl", name = "old" }), "Loco 100")
	T.eq(cw.nameOf({ model = "gone.mdl", mu = "gone.mu", name = "old" }), "old")
	T.eq(cw.pictureOf({ model = "loco100.mdl" }), "loco100.mdl.tga")
	T.eq(cw.pictureOf({ model = "gone.mdl" }), nil)
	T.eq(cw.pictureOf({}), nil)
end)

------------------------------------------------------------------------
-- the ratings
------------------------------------------------------------------------

T.test("the month's rating reaches the milestones through the save; express fares off: none", function()
	for _, off in ipairs({ false, true }) do
		local w = world()
		local on = not off
		local fs = { T.feature("aom_window"), T.feature("express_fare") }
		local s = T.dispatch.script(fs, function()
			return { aom_window = { enabled = true, hints = true }, express_fare = { enabled = on, modes = "rail" } }, true
		end)
		s.update(nil, w.state, 1)
		w.state.data.f.express_fare = { month = 0, news = news(0, { limited = 90 }, 97.5) }
		w.state.data.v.express_fare = 1
		for _ = 1, 3 do
			w.gameTime = w.gameTime + 1000
			s.update(nil, w.state, 1)
		end
		T.eq(marksOf(w), off and "" or "express(skipped) limited", tostring(off))
		T.eq(saved(w).service and saved(w).service.kmh, not off and 97.5 or nil)
	end
end)

T.test("a rating and a speed on one day: both, the rating's edition first", function()
	local c = company.clean(nil)
	company.follow(c, 1, 120, WHO, on(1950, 4, 1), 1)
	company.finish(c, { 1 })
	company.rate(c, { month = 5, y = 1950, m = 4, d = 1, tiers = { express = { kmh = 70 } } })
	local e = company.editions(c, true)
	T.eq(e[1].key, "express"); T.eq(e[2].key, "speed100")
end)

T.test("the reading's figures are in the save for the readout", function()
	local w = world()
	for id = 1, 30 do addTrain(w, id, { 2 }); w.speeds[id] = near(50) end
	local step = workers(w, 2)
	step(60)
	local f = saved(w).look
	T.eq(f.trains, 30); T.eq(f.candidates, 30); T.eq(f.read, 20)
	T.truthy(f.at > 0)
end)

T.test("readout: records, milestones, runs and the reading's figures out of the saved state, nothing written", function()
	local w = world()
	addTrain(w, 10, { 1 }); onLine(w, 11, 500, { 601, 602 }, 1, { 700, 100 })
	local step = workers(w, 1)
	run(w, 10, step, 100); w.speeds[10] = 0; step()
	w.speeds[11] = near(210); step()
	local readout = require(ROOT .. "company_readout.lua")
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 4242 end }
	w.add(4242, "GAME_SCRIPT", { state = w.state:get() })
	local sets = w.state.sets
	local r = readout.readout()
	T.eq(r.why, nil); T.eq(r.speed.kmh, 210); T.eq(r.marks.speed100.kmh, 100); T.eq(r.runs["11"].kmh, 210)
	T.eq(r.speed.from, "e601"); T.eq(r.speed.to, "e602")
	T.eq(table.concat(r.editions, ","), "speed100"); T.eq(r.look.limit, 20); T.eq(r.look.trains, 2)
	T.eq(w.state.sets, sets); T.eq(#w.sent, 0)
	-- unreadable: said why, nothing raised
	api.engine.system.gameScriptSystem = nil
	r = readout.readout()
	T.truthy(r.why); T.eq(next(r.marks), nil)
end)
