-- heritage_train (the watching only): the first passenger train with 120
-- months on one line, its sale or a new leading vehicle noticed once a
-- game, the town, line and price kept; over workers, saves and loads.
local T = ...

local ROOT = "hummer_age_of_mobility::/features/heritage_train/"
local logic = require(ROOT .. "logic.lua")
local AOM = "hummer_age_of_mobility"
local RAIL, ROAD = 1, 0
-- the month's length here, and an update's step (game ms)
local MONTH, STEP = 100000, 200
local PRICES = { ["loco.mdl"] = 1000, ["fast.mdl"] = 5000, ["coach.mdl"] = 100, ["van.mdl"] = 70, ["emu.mdl"] = 800 }

------------------------------------------------------------------------
-- a world with railway vehicles
------------------------------------------------------------------------

-- the vehicles of a train: "loco@0 coach@0" (model, purchase time)
local function consist(text)
	local out = {}
	for model, bought, r in text:gmatch("([%w_]+)@(%-?%d+)(r?)") do
		out[#out + 1] = { part = { modelId = model .. ".mdl", reversed = r == "r" }, purchaseTime = tonumber(bought) }
	end
	return T.mock.userdata(out)
end

local function world(params)
	local w = T.mock.world()
	w.modParams = params or { dev_tests = 2 }
	w.rev, w.list, w.reads, w.lists, w.balance, w.invalid = {}, {}, {}, 0, 1000000, {}
	w.prices = {}
	for k, v in pairs(PRICES) do w.prices[k] = v end
	w.names = { [50] = "Line One", [51] = "Line Two", [70] = "Aytown", [71] = "Beetown" }
	api.type.enum.Carrier = { ROAD = ROAD, RAIL = RAIL }
	api.type.enum.TransportVehicleState = { IN_DEPOT = 0, EN_ROUTE = 1, AT_TERMINAL = 2, GOING_TO_DEPOT = 3 }
	api.type.enum.TransportMode = { TRAM = 4, ELECTRIC_TRAM = 5, TRAIN = 7, ELECTRIC_TRAIN = 8, TRAM_TRACK = 15, ELECTRIC_TRAM_TRACK = 16 }
	api.res.cargoTypeRep = { getPassengerCargoTypeId = function() return 0 end, forEachCargoType = function(_, fn) fn(0) end }
	-- models with seats of their own
	w.seats = { ["coach.mdl"] = 60, ["emu.mdl"] = 40 }
	-- what the shop calls them, and their pictures there
	w.known = { ["loco.mdl"] = { name = "Old Loco", icon3d = "loco3d.tga" }, ["emu.mdl"] = { name = "Emu Front", icon3d = "emu3d.tga" } }
	w.units = { ["emu.mu"] = "Emu Series" }
	api.res.multipleUnitRep = {
		find = function(name) w.unit = name return w.units[name] and 1 or -1 end,
		get = function() return { name = w.units[w.unit] } end,
	}
	-- a model's id is its name here
	api.res.modelRep = {
		getName = function(id) return id end,
		find = function(name) return w.prices[name] and #name or -1 end,
		get = function()
			local entry = { capacity = w.seats[w.name] or 0, cargoTypeSet = { cargoClassesIncluded = { "PASSENGERS" }, cargoTypesIncluded = {} } }
			return { metadata = { description = w.known[w.name], cost = { price = w.asked }, transportVehicle = { compartments = { { loadConfigs = { { cargoEntry = entry } } } } } } }
		end,
	}
	local find = api.res.modelRep.find
	api.res.modelRep.find = function(name) w.asked, w.name = w.prices[name], name return find(name) end
	api.engine.getRevision = function(id) return { num = { w.rev[id] and w.rev[id][1] or 1, w.rev[id] and w.rev[id][2] or 0, 0 } } end
	api.engine.util.vehicle = { getVehiclesByCarrier = function(c)
		T.eq(c, RAIL, "railways only are asked for")
		w.lists = w.lists + 1
		return T.mock.userdata(w.list)
	end }
	api.engine.util.finance = { getPlayersBalance = function() return w.balance end }
	api.engine.util.getEntityName = function(e) return w.names[e] end
	api.engine.util.getCalendarDate = function(t)
		if w.noDate then error("no date") end
		local m = math.floor(t / MONTH)
		return { year = 1900 + math.floor(m / 12), month = m % 12 + 1, day = 1 }
	end
	api.engine.system.stationSystem = { getTown = function(st)
		if w.noTown then return -1 end
		return st == 61 and 70 or st == 62 and 71 or -1
	end }
	local inner = api.engine.getComponent
	api.engine.getComponent = function(e, t)
		if t == "TRANSPORT_VEHICLE" then
			w.reads[#w.reads + 1] = e
			if w.unread == e then error("unreadable") end
		end
		if w.invalid[e] then error("Invalid entity") end
		return inner(e, t)
	end
	local exists = api.engine.entityExists
	api.engine.entityExists = function(e)
		if w.noExists then error("no answer") end
		if w.existsNil then return nil end
		return not w.invalid[e] and exists(e)
	end
	w.add(60, "STATION_GROUP", { stations = T.mock.userdata({ 61 }) })
	w.add(63, "STATION_GROUP", { stations = T.mock.userdata({ 62 }) })
	w.add(50, "LINE", { stops = T.mock.userdata({ { stationGroup = 60 }, { stationGroup = 63 } }) })
	w.add(51, "LINE", { stops = T.mock.userdata({ { stationGroup = 63 }, { stationGroup = 60 } }) })
	-- o: line, state, seats, own, modes
	function w.train(id, vehicles, o)
		o = o or {}
		w.add(id, "TRANSPORT_VEHICLE", {
			line = o.line or 50, state = o.state or 1,
			config = { capacities = T.mock.userdata({ o.seats or 40, 0 }), transportModes = o.modes or { [7] = true } },
			transportVehicleConfig = { vehicles = consist(vehicles), muFileNames = T.mock.userdata({ o.mu }) },
		})
		w.add(id, "PLAYER_OWNED", { player = o.own == false and 3 or 99 })
		w.list[#w.list + 1] = id
		return w.components[id].TRANSPORT_VEHICLE
	end
	function w.change(id, vehicles)
		w.components[id].TRANSPORT_VEHICLE.transportVehicleConfig.vehicles = consist(vehicles)
		w.rev[id] = { w.rev[id] and w.rev[id][1] or 1, (w.rev[id] and w.rev[id][2] or 0) + 12 }
	end
	-- as in the game once time has gone on: the entity still exists, its
	-- components are gone
	function w.sell(id)
		w.components[id] = {}
		w.rev[id] = { (w.rev[id] and w.rev[id][1] or 1) + 2, 1 }
		for i, x in ipairs(w.list) do if x == id then table.remove(w.list, i) break end end
	end
	-- as in the game while it is paused: no entity any more, and reading it
	-- raises, until time goes on (measured 2026-12-28, build 40464)
	function w.sellPaused(id)
		w.sell(id)
		w.invalid[id] = true
	end
	function w.goOn() w.invalid = {} end
	function w.slice() return ((w.state:get() or {}).f or {}).heritage_train end
	return w
end

-- a session: updates go round workers with caches of their own
local MODULES = { ROOT .. "logic.lua", ROOT .. "world.lua" }
local function session(w, workers)
	local S = { all = {}, turn = 0 }
	for i = 1, workers or 3 do S.all[i] = T.worker({ "dev_tests", "heritage_train" }, w, { modules = MODULES }) end
	function S.update(n)
		for _ = 1, n or 1 do
			S.turn = S.turn % #S.all + 1
			S.all[S.turn].update(nil, w.state, 0.2)
		end
	end
	-- n months, each begun and looked through
	function S.months(n)
		for _ = 1, n do
			w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
			local updates = math.ceil(#w.list / 5) + 4
			for _ = 1, updates do
				S.update()
				w.gameTime = w.gameTime + STEP
			end
		end
	end
	function S.event(name, p) return S.all[1].handleEvent(nil, w.state, "", AOM, name, p) end
	S.update()
	return S
end

local function months(w, id)
	local e = logic.find(w.slice().months, id)
	return e and e.months
end

-- a world with one train at 120 months, named
local function named(vehicles, o, workers)
	local w = world()
	w.train(10, vehicles or "loco@5 coach@5 coach@6", o)
	local S = session(w, workers)
	S.months(120)
	T.eq(w.slice().phase, "named")
	return w, S
end

------------------------------------------------------------------------
-- the rules alone
------------------------------------------------------------------------

T.test("entries: packed, found, replaced; ids that end alike are told apart", function()
	local a = { id = 5, num = 1, line = 50, months = 7, lead = logic.hash("a.mdl"), bought = 123456789012 }
	local b = { id = 25, num = 3, line = 51, months = 119, lead = logic.hash("b.mdl"), bought = -800 }
	local text = logic.pack(b) .. logic.pack(a)
	T.eq(logic.find(text, 5).bought, 123456789012)
	T.eq(logic.find(text, 25).bought, -800)
	T.eq(logic.find(text, 2), nil); T.eq(logic.find(text, 1), nil)
	a.months = 1000
	text = logic.replace(text, a)
	T.eq(logic.find(text, 5).months, 1000); T.eq(logic.find(text, 25).months, 119)
	T.eq(#logic.list(text), 2)
	T.eq(logic.replace(text, { id = 9, num = 1, line = 1, months = 1, lead = "f", bought = 1 }), text, "not there: as it was")
	T.truthy(logic.hash("a.mdl") ~= logic.hash("b.mdl"))
	T.truthy(#logic.hash(("vehicle/train/"):rep(30)) <= 8, "short for a long name")
end)

T.test("entries: nil, empty and broken text raise nothing", function()
	for _, text in ipairs({ "", ";", ";;;", "5", "5,", "5,1,50", "5,1,50,x,y,z;", "junk;5,1,50,7,ff", ",,,,,;" }) do
		T.eq(logic.find(text, 5), nil, text)
		T.eq(#logic.list(text), 0, text)
		T.eq(#logic.ripe(text), 0, text)
	end
	T.eq(logic.find(nil, 5), nil); T.eq(logic.find({}, 5), nil); T.eq(#logic.list(nil), 0)
	T.eq(logic.find("5,1,50,7,ff,3;", nil), nil); T.eq(logic.find("5,1,50,7,ff,3;", 0 / 0), nil)
	T.eq(#logic.list("junk;5,1,50,7,ff,3;half,1"), 1, "the good one is kept")
	T.eq(#logic.parts(nil), 0); T.eq(#logic.parts("a.mdl;;,"), 0)
end)

T.test("vehicles: any file name comes back as it went in", function()
	local parts = { { model = "mod::/a, b;c%2C%.mdl", bought = 5, reversed = true }, { model = "客車.mdl", bought = -1, reversed = false } }
	local back = logic.parts(logic.packParts(parts))
	T.eq(#back, 2)
	for i, p in ipairs(parts) do for k, v in pairs(p) do T.eq(back[i][k], v, i .. k) end end
end)

T.test("ripe: the first there, then the one bought first, then the lower id", function()
	local function e(id, n, bought) return logic.pack({ id = id, num = 1, line = 50, months = n, lead = "f", bought = bought }) end
	local function ids(text)
		local out = {}
		for i, x in ipairs(logic.ripe(text)) do out[i] = x.id end
		return table.concat(out, " ")
	end
	T.eq(ids(e(1, 119, 0) .. e(2, 120, 9) .. e(3, 120, 4) .. e(4, 120, 4) .. e(5, 121, 50)), "5 3 4 2")
end)

T.test("price: the vehicles' sum, the last known one when a vehicle has none", function()
	local function of(m) return PRICES[m] end
	T.eq(logic.price({ { model = "loco.mdl" }, { model = "coach.mdl" }, { model = "coach.mdl" } }, of, 7), 1200)
	T.eq(logic.price({ { model = "loco.mdl" }, { model = "gone.mdl" } }, of, 7), 7)
	T.eq(logic.price({ { model = "gone.mdl" } }, of), nil)
	T.eq(logic.price({}, of, 7), 7)
end)

T.test("clean: nil, empty, odd and circular slices", function()
	local cyc = {}
	cyc.months, cyc.train = cyc, cyc
	for i, s in pairs({ [1] = 5, [2] = "x", [3] = {}, [4] = { phase = "watch", months = {}, month = "x" }, [5] = cyc, [6] = T.mock.userdata({}),
		[7] = { phase = "named" }, [8] = { phase = "named", train = { id = 5 } } }) do
		local c = logic.clean(s)
		T.eq(c.phase, "watch", i); T.eq(c.months, "", i); T.eq(c.month, nil, i)
	end
	T.eq(logic.clean(nil).phase, "watch")
	T.eq(logic.clean({ phase = "watch", months = "", month = 5, todo = "1,2" }).month, nil, "half a look: looked at again")
	T.eq(logic.clean({ phase = "later" }).phase, "later", "a phase nobody knows is not begun again")
end)

T.test("clean: a look's broken numbers go, the good ones stay", function()
	local function of(o)
		local s = { phase = "watch", months = "", month = 50, todo = "", next = "", tried = 5, waits = 10, waitsFrom = 45 }
		for k, v in pairs(o) do s[k] = v ~= "none" and v or nil end
		return logic.clean(s)
	end
	local s = of({})
	T.eq(s.tried, 5); T.eq(s.waitsFrom, 45); T.eq(s.todo, ""); T.eq(s.next, ""); T.eq(s.month, 50)
	T.eq(of({ tried = 0 }).tried, 0); T.eq(of({ waitsFrom = 50 }).waitsFrom, 50, "waited for since this month")
	for _, odd in ipairs({ -1, 0.5, 0 / 0, math.huge, "5", {} }) do T.eq(of({ tried = odd }).tried, nil, tostring(odd)) end
	for _, odd in ipairs({ 51, 0 / 0, "45", {} }) do T.eq(of({ waitsFrom = odd }).waitsFrom, nil, tostring(odd)) end
	for _, odd in ipairs({ "none", 0 / 0, "50", {} }) do
		s = of({ month = odd })
		T.eq(s.month, nil); T.eq(s.waitsFrom, nil); T.eq(s.todo, nil, "looked at again"); T.eq(s.next, nil); T.eq(s.tried, nil)
	end
end)

T.test("fate: gone is sold, by the revision or by the missing vehicle alone; unknown is nothing", function()
	local h = { id = 5, num = 1, lead = "a.mdl", bought = 3, parts = "a.mdl,3,0;" }
	local parts = { { model = "a.mdl", bought = 3 } }
	T.eq(logic.fate(h, { gone = true, num = 1 }), "sold")
	T.eq(logic.fate(h, { gone = true }), "sold")
	T.eq(logic.fate(h, { num = 3, parts = { { model = "a.mdl", bought = 4 } } }), "sold")
	T.eq(logic.fate(h, { num = 3, parts = {} }), nil, "its vehicles unread: not told")
	T.eq(logic.fate(h, { num = 3, parts = parts }), "changed", "its lead is there: the same train, its number to be kept new")
	T.eq(logic.fate(h, { num = 1, parts = parts }), "same")
	T.eq(logic.fate(h, { num = 1, parts = { { model = "a.mdl", bought = 4 } } }), "replaced")
	T.eq(logic.fate(h, nil), nil); T.eq(logic.fate(h, { parts = parts }), "same"); T.eq(logic.fate(h, { parts = { { model = "b.mdl", bought = 3 } } }), nil); T.eq(logic.fate(h, { num = 1, parts = {} }), nil)
end)

T.test("take: ids by fives, a broken rest dropped", function()
	local ids, rest = logic.take("1,22,3,4,5,6", 5)
	T.eq(table.concat(ids, " "), "1 22 3 4 5"); T.eq(rest, "6")
	ids, rest = logic.take(rest, 5)
	T.eq(#ids, 1); T.eq(rest, "")
	ids, rest = logic.take("x", 5)
	T.eq(#ids, 0); T.eq(rest, "")
end)

------------------------------------------------------------------------
-- C1: the heritage train found
------------------------------------------------------------------------

T.test("C1: 119 months are not enough, 120 are; town, line, vehicles and price are kept", function()
	local w = world()
	w.train(10, "loco@5 coach@5r coach@6")
	local S = session(w)
	S.months(119)
	T.eq(w.slice().phase, "watch"); T.eq(months(w, 10), 119)
	S.months(1)
	local s = w.slice()
	T.eq(s.phase, "named"); T.eq(s.months, nil, "the months are dropped"); T.eq(s.todo, nil); T.eq(s.next, nil)
	T.eq(s.train.id, 10); T.eq(s.train.lead, "loco.mdl"); T.eq(s.train.bought, 5)
	T.eq(s.train.lineName, "Line One"); T.eq(s.train.town, 70); T.eq(s.train.townName, "Aytown")
	T.eq(s.train.price, 1200); T.eq(s.train.month, 1910 * 12)
	local parts = logic.parts(s.train.parts)
	T.eq(#parts, 3); T.eq(parts[2].reversed, true)
	T.eq(w.logsWith("the heritage train is 10"), 1)
	T.eq(#w.sent, 0, "nothing is sent")
end)

T.test("C1: another line begins at 0, other stops do not", function()
	local w = world()
	local tv = w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(100)
	w.components[50].LINE.stops = T.mock.userdata({ { stationGroup = 63 } })
	S.months(1)
	T.eq(months(w, 10), 101, "stops")
	tv.line = 51
	S.months(1)
	T.eq(months(w, 10), 0, "line")
	S.months(119)
	T.eq(w.slice().phase, "watch")
	S.months(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.lineName, "Line Two"); T.eq(w.slice().train.town, 71)
end)

T.test("C1: a new leading vehicle begins at 0, of the same model too; the coaches may change", function()
	for tag, c in pairs({
		same = { "loco@900 coach@5", 0 }, other = { "fast@900 coach@5", 0 },
		fewer = { "loco@5", 11 }, more = { "loco@5 coach@5 coach@900 coach@900", 11 }, all = { "loco@5 coach@900", 11 },
		front = { "fast@900 loco@5 coach@5", 11 }, turned = { "coach@5 loco@5", 11 },
	}) do
		local w = world()
		w.train(10, "loco@5 coach@5")
		local S = session(w)
		S.months(10)
		w.change(10, c[1])
		S.months(1)
		T.eq(months(w, 10), c[2], tag)
	end
end)

T.test("C1: an engine put in front does not become the lead", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(60)
	w.change(10, "fast@900 loco@5 coach@5")
	S.months(60)
	T.eq(w.slice().train.lead, "loco.mdl"); T.eq(w.slice().train.bought, 5)
end)

T.test("C1: months in the depot or on no line are not counted, and nothing is lost", function()
	local w = world()
	local tv = w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(10)
	tv.state = 0
	S.months(5)
	T.eq(months(w, 10), 10, "depot")
	tv.line = -1
	S.months(5)
	T.eq(months(w, 10), 10, "depot, no line")
	tv.state, tv.line = 1, 50
	S.months(1)
	T.eq(months(w, 10), 11)
	tv.state = 3
	S.months(1)
	T.eq(months(w, 10), 12, "on its way to the depot")
	-- begins in the depot
	w.train(11, "loco@7 coach@7", { state = 0 })
	w.train(12, "loco@7 coach@7", { line = -1 })
	S.months(1)
	T.eq(months(w, 11), 0); T.eq(months(w, 12), nil)
end)

T.test("C1: no freight train, light rail or other company's; mixed trains and multiple units are", function()
	local w = world()
	w.train(1, "loco@1 van@1", { seats = 0 })
	w.train(2, "emu@1", { modes = { [16] = true } })
	w.train(3, "emu@1", { modes = { [4] = 1 } })
	w.train(4, "loco@1 coach@1", { own = false })
	w.train(5, "loco@9 van@9 coach@9")
	w.train(6, "emu@8 emu@8")
	local S = session(w)
	S.months(3)
	for id = 1, 4 do T.eq(months(w, id), nil, id) end
	T.eq(months(w, 5), 3); T.eq(months(w, 6), 3)
	S.months(117)
	T.eq(w.slice().train.id, 6, "the same month: the one bought first")
end)

T.test("C1: the engine alone while its coaches are changed keeps its months", function()
	local w = world()
	local tv = w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(10)
	tv.config.capacities = T.mock.userdata({ 0, 0 })
	S.months(1)
	T.eq(months(w, 10), 10)
	tv.config.capacities = T.mock.userdata({ 40, 0 })
	S.months(1)
	T.eq(months(w, 10), 11)
end)

T.test("an id used again after a sale begins anew; a sold train's months go", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	w.train(11, "loco@5 coach@5")
	local S = session(w)
	S.months(50)
	w.sell(10); w.sell(11)
	w.train(10, "loco@900 coach@900")
	S.months(1)
	T.eq(months(w, 10), 1); T.eq(months(w, 11), nil)
end)

-- whether a load keeps the revisions is not measured: a train whose lead is
-- still there is the same one
T.test("every revision changed by a load: no train is sold or begins anew, and the new number is kept", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	w.train(11, "loco@6 coach@6", { seats = 0 })
	local S = session(w)
	S.months(60)
	w.rev[10] = { 7, 3 }
	S = session(w)
	S.months(1)
	T.eq(months(w, 10), 61); T.eq(logic.find(w.slice().months, 10).num, 7)
	S.months(59)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.num, 7)
	w.rev[10] = { 9, 0 }
	S = session(w)
	S.update(30)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.num, 9)
	T.eq(#logic.parts(w.slice().train.parts), 2); T.eq(w.slice().train.price, 1100)
	w.sell(10)
	S.update()
	T.eq(w.slice().phase, "choice"); T.eq(w.slice().given.how, "sold")
end)

T.test("another number and the vehicles unread: the months are kept", function()
	local w = world()
	local tv = w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(10)
	local kept = tv.transportVehicleConfig.vehicles
	w.rev[10] = { 7, 3 }
	tv.transportVehicleConfig.vehicles = nil
	S.months(1)
	T.eq(months(w, 10), 10)
	tv.transportVehicleConfig.vehicles = kept
	S.months(1)
	T.eq(months(w, 10), 11)
end)

-- two trains counted to 120 in one look, 10 the first; the look's last
-- update, which decides, still to come
local function deciding(line)
	local w = world()
	w.train(10, "loco@5 coach@5")
	w.train(11, "loco@6 coach@6", { line = line })
	local S = session(w)
	S.months(119)
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	S.update(2)
	T.eq(w.slice().todo, ""); T.eq(w.slice().phase, "watch")
	T.eq(logic.find(w.slice().next, 10).months, 120)
	return w, S
end

T.test("deciding: the first one sold or its lead replaced since it was counted: the second one's turn", function()
	for how, change in pairs({
		sold = function(w) w.sell(10) end,
		["sold, its id used again"] = function(w) w.sell(10) w.train(10, "loco@900 coach@900") end,
		replaced = function(w) w.change(10, "loco@900 coach@5") end,
	}) do
		local w, S = deciding()
		change(w)
		S.update()
		T.eq(w.slice().phase, "named", how); T.eq(w.slice().train.id, 11, how); T.eq(w.slice().train.bought, 6, how)
	end
	local w, S = deciding()
	S.update()
	T.eq(w.slice().train.id, 10, "nothing happened: the first")
end)

T.test("deciding: the first one unreadable for a while: waited for, not passed over", function()
	for how, unread in pairs({
		train = function(w) w.unread = 10 return function() w.unread = nil end end,
		vehicles = function(w)
			local config = w.components[10].TRANSPORT_VEHICLE.transportVehicleConfig
			local kept = config.vehicles
			config.vehicles = nil
			return function() config.vehicles = kept end
		end,
	}) do
		local w, S = deciding()
		local again = unread(w)
		S.update()
		T.eq(w.slice().phase, "watch", how); T.eq(w.slice().waits, 10, how)
		S.months(1)
		T.eq(w.slice().phase, "watch", how .. ", a month later"); T.eq(w.slice().waits, 10, how)
		again()
		S.months(1)
		T.eq(w.slice().phase, "named", how); T.eq(w.slice().train.id, 10, how); T.eq(w.slice().waits, nil, how)
	end
end)

T.test("waiting for its town: it stays in front of one that has more months by now", function()
	local w, S = deciding()
	w.noTown = true
	S.update()
	T.eq(w.slice().waits, 10)
	w.components[10].TRANSPORT_VEHICLE.state = 0
	S.months(2)
	T.eq(months(w, 10), 120); T.eq(months(w, 11), 122); T.eq(w.slice().waits, 10)
	w.noTown = nil
	S.months(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 10)
end)

T.test("waiting for its town, then sold or on another line: the next one's turn", function()
	for how, change in pairs({
		sold = function(w) w.sell(10) end,
		line = function(w) w.components[10].TRANSPORT_VEHICLE.line = 51 end,
	}) do
		local w, S = deciding()
		w.noTown = true
		S.update()
		change(w)
		S.months(1)
		T.eq(w.slice().waits, 11, how)
		w.noTown = nil
		S.months(1)
		T.eq(w.slice().train.id, 11, how)
	end
end)

-- 10's line without its first station, 11 on another line; load: every
-- month in a session of its own, as after a save and a load
local function stuck(load)
	local w, S = deciding(51)
	local stops = w.components[50].LINE.stops
	w.components[50].LINE.stops = T.mock.userdata({})
	S.update()
	T.eq(w.slice().phase, "watch"); T.eq(w.slice().waits, 10); T.eq(w.slice().waitsFrom, 1910 * 12)
	return w, function(n)
		for _ = 1, n do
			if load then S = session(w) end
			S.months(1)
		end
	end, function() w.components[50].LINE.stops = stops end
end

T.test("waiting: on its line no more, that line deleted or without a stop: the next one's turn at once", function()
	for _, load in ipairs({ false, true }) do
		for _, deleted in ipairs({ true, false }) do
			local w, months_ = stuck(load)
			if deleted then w.components[50] = {} w.names[50] = nil end
			local tv = w.components[10].TRANSPORT_VEHICLE
			tv.line, tv.state = -1, 0
			months_(1)
			T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 11); T.eq(w.slice().train.town, 71)
			T.eq(w.slice().waits, nil); T.eq(w.slice().waitsFrom, nil)
		end
	end
end)

T.test("waiting: twelve months at most, then the next one's turn", function()
	for _, load in ipairs({ false, true }) do
		local w, months_ = stuck(load)
		months_(11)
		T.eq(w.slice().phase, "watch"); T.eq(w.slice().waits, 10)
		months_(1)
		T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 11)
	end
end)

T.test("waiting: readable again within the twelve months: the first one", function()
	for _, load in ipairs({ false, true }) do
		for _, n in ipairs({ 1, 11 }) do
			local w, months_, back = stuck(load)
			months_(n)
			back()
			months_(1)
			T.eq(w.slice().phase, "named", n); T.eq(w.slice().train.id, 10, n)
		end
	end
end)

T.test("waiting over: with no other one it is taken once it can be read, and a later one is not waited for", function()
	local w, months_, back = stuck()
	w.sell(11)
	months_(30)
	T.eq(w.slice().phase, "watch"); T.eq(w.slice().waits, 10); T.eq(w.slice().waitsFrom, 1910 * 12)
	back()
	months_(1)
	T.eq(w.slice().train.id, 10)
	-- 11 cannot be read either, 12 can
	w, months_ = stuck()
	w.components[51].LINE.stops = T.mock.userdata({})
	w.add(52, "LINE", { stops = T.mock.userdata({ { stationGroup = 63 } }) })
	w.names[52] = "Line Three"
	w.train(12, "loco@7 coach@7", { line = 52 })
	months_(119)
	T.eq(w.slice().phase, "watch")
	months_(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 12)
end)

T.test("waiting over, then sold: the next one that cannot be read has twelve months of its own", function()
	for _, read in ipairs({ false, true }) do -- sold before the look reads it, or after
		local w, months_ = stuck()
		w.components[51].LINE.stops = T.mock.userdata({})
		w.add(52, "LINE", { stops = T.mock.userdata({ { stationGroup = 63 } }) })
		w.names[52] = "Line Three"
		w.train(12, "loco@7 coach@7", { line = 52 })
		months_(114)
		T.eq(w.slice().waits, 10); T.eq(w.slice().waitsFrom, 1910 * 12)
		if not read then w.sell(10) end
		w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
		local S = session(w) -- its first update lists the trains
		S.update()
		T.eq(w.slice().todo, "")
		if read then w.sell(10) end
		S.update()
		T.eq(w.slice().waits, 11); T.eq(w.slice().waitsFrom, 1910 * 12 + 115)
		S.months(11)
		T.eq(months(w, 12), 126, "there are ten years on another one")
		T.eq(w.slice().phase, "watch"); T.eq(w.slice().waits, 11)
		S.months(1)
		T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 12)
	end
end)

-- the slice as a save could hand it over, the look's last update to come
local function handedOver(change)
	local w = stuck()
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	local S = session(w)
	S.update()
	T.eq(w.slice().todo, "")
	local root = w.state:get()
	change(root.f.heritage_train)
	w.state:set(root)
	return w, session(w)
end

T.test("broken numbers of a look in the save: nothing raises, and the first train is found all the same", function()
	for tag, change in pairs({
		half = function(s) s.tried = 0.5 end, below = function(s) s.tried = -3 end, nan = function(s) s.tried = 0 / 0 end,
		month = function(s) s.month = nil end, ["month's text"] = function(s) s.month = "x" end,
		later = function(s) s.waitsFrom = s.month + 1000 end,
	}) do
		local w, S = handedOver(change)
		S.months(14)
		T.eq(w.logsWith("failed"), 0, tag)
		T.eq(w.slice().phase, "named", tag); T.eq(w.slice().train.id, 11, tag)
	end
end)

T.test("a save from before the waiting had an end: it is given one", function()
	local w, S = handedOver(function(s) s.waitsFrom = nil end)
	S.update()
	local from = w.slice().waitsFrom
	T.eq(w.slice().waits, 10); T.eq(from, 1910 * 12 + 1)
	S.months(11)
	T.eq(w.slice().phase, "watch")
	S.months(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 11)
end)

T.test("many with ten years and no line left: five an update, and the one after them is found", function()
	local w = world()
	for id = 1, 12 do w.train(id, "loco@5 coach@5") end
	w.train(13, "loco@9 coach@9", { line = 51 })
	local S = session(w)
	S.months(119)
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	S.update(4)
	T.eq(w.slice().todo, "")
	for id = 1, 12 do w.components[id].TRANSPORT_VEHICLE.line = -1 end
	w.components[50] = {}
	for _ = 1, 3 do
		T.eq(w.slice().phase, "watch")
		w.reads = {}
		S.all[1] = T.worker({ "dev_tests", "heritage_train" }, w, { modules = MODULES })
		S.update()
		T.truthy(#w.reads <= 6, #w.reads)
	end
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 13); T.eq(w.slice().tried, nil)
end)

T.test("deciding: the number read last is the one kept", function()
	local w, S = deciding()
	w.rev[10] = { 9, 1 }
	S.update()
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 10); T.eq(w.slice().train.num, 9)
end)

T.test("the town: the station of its group the line stops at; the first one without a usable number", function()
	for _, c in ipairs({ { { 61, 62 }, 1, 71 }, { { 61, 62 }, 0, 70 }, { { 62, 61 }, 1, 70 }, { { 61, 62 }, nil, 70 }, { { 61, 62 }, 2, 70 },
		{ { 61, 62 }, -1, 70 }, { { 61, 62 }, 0.5, 70 }, { { 61, 62 }, "x", 70 }, { { 61, 62 }, 0 / 0, 70 },
		-- one station in the group, as every stop measured on 2026-12-27
		{ { 61 }, 0, 70 }, { { 62 }, 0, 71 } }) do
		local w = world()
		w.components[60].STATION_GROUP.stations = T.mock.userdata(c[1])
		w.components[50].LINE.stops = T.mock.userdata({ { stationGroup = 60, station = c[2] }, { stationGroup = 63, station = 0 } })
		local place = require(ROOT .. "world.lua").place(50)
		T.eq(place and place.town, c[3], tostring(c[2]) .. " of " .. #c[1])
	end
end)

T.test("a train sold in the middle of a look, and one that cannot be read", function()
	local w = world()
	for id = 1, 12 do w.train(id, "loco@5 coach@5") end
	local S = session(w)
	S.months(5)
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	S.update(2) -- the list, then the first five
	T.truthy(w.slice().todo ~= nil, "under way")
	w.sell(7)
	w.unread = 8
	S.update(6)
	T.eq(months(w, 7), nil)
	T.eq(months(w, 8), 5, "kept as it was")
	T.eq(months(w, 9), 6)
end)

T.test("an update reads five trains at most, and the trains are listed once a month", function()
	local w = world()
	for id = 1, 23 do w.train(id, "loco@5 coach@5") end
	local S = session(w)
	S.months(1)
	local lists = w.lists
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	for _ = 1, 40 do
		w.reads = {}
		S.update()
		T.truthy(#w.reads <= 5, #w.reads)
	end
	T.eq(w.lists, lists + 1)
	T.eq(#logic.list(w.slice().months), 23)
	for id = 1, 23 do T.eq(months(w, id), 2, id) end
end)

T.test("the town cannot be read: asked again next month, and it stays the first", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(1)
	w.train(11, "loco@1 coach@1") -- a month behind, though bought first
	w.noTown = true
	S.months(121)
	T.eq(w.slice().phase, "watch"); T.eq(w.slice().waits, 10); T.eq(months(w, 11), 121)
	w.noTown = nil
	S.months(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 10); T.eq(w.slice().waits, nil)
end)

T.test("C1: no trains, no date, no list: nothing raises and nothing is counted", function()
	local w = world()
	local S = session(w)
	S.months(3)
	T.eq(w.slice().phase, "watch"); T.eq(w.slice().months, "")
	w.noDate = true
	S.update(20)
	w.noDate = nil
	api.engine.util.vehicle = nil
	S.months(2)
	T.eq(w.logsWith("failed"), 0)
end)

------------------------------------------------------------------------
-- C3, C4, C16: given up
------------------------------------------------------------------------

T.test("C3: sold: the next update knows, also while paused; the price is the shop's then, all vehicles", function()
	for _, how in ipairs({ "sell", "sellPaused" }) do
		local w, S = named()
		for k, v in pairs(w.prices) do w.prices[k] = v * 2 end
		w[how](10)
		S.update()
		local s = w.slice()
		T.eq(s.phase, "choice", how); T.eq(s.given.how, "sold"); T.eq(s.given.price, 2400); T.eq(s.given.month, 1910 * 12)
		T.eq(s.train.townName, "Aytown"); T.eq(#logic.parts(s.train.parts), 3)
		T.eq(type(s.falls), "boolean", "the window tells the game script's answer from the start")
		-- the price stays, also once time goes on
		w.goOn()
		w.prices["loco.mdl"] = 9
		S.months(24)
		T.eq(w.slice().given.price, 2400)
		T.eq(w.logsWith("was given up"), 1); T.eq(#w.sent, 0)
	end
end)

-- What getRevision gives for it then is not measured. Raising, the next
-- update sees the sale. Still the old one, only a look that is due anyway
-- does: this tells that it is seen some time, not that it is in time
T.test("C3: sold while paused, its revision raising or still the old one: seen all the same", function()
	for tag, revision in pairs({ raises = function() error("Invalid entity") end, old = function() return { num = { 1, 0, 0 } } end }) do
		local w, S = named()
		w.sellPaused(10)
		api.engine.getRevision = revision
		S.update(tag == "raises" and 1 or 24)
		T.eq(w.slice().phase, "choice", tag); T.eq(w.slice().given.how, "sold", tag)
	end
end)

T.test("C3: the leading vehicle replaced, by the same model too: the vehicles of before are kept", function()
	for _, v in ipairs({ "loco@900 coach@5 coach@6", "fast@900 coach@5 coach@6", "coach@5 coach@6" }) do
		local w, S = named()
		w.change(10, v)
		S.update()
		local s = w.slice()
		T.eq(s.phase, "choice", v); T.eq(s.given.how, "replaced"); T.eq(s.given.price, 1200)
		T.eq(logic.parts(s.train.parts)[1].model, "loco.mdl")
	end
end)

T.test("C3: other vehicles changed: no choice, the vehicles and the price kept new, the lead the old one", function()
	local w, S = named()
	for v, price in pairs({ ["loco@5 coach@900"] = 1100, ["loco@5 coach@5 coach@6 coach@900"] = 1300, ["fast@900 loco@5 coach@5"] = 6100, ["loco@5"] = 1000 }) do
		w.change(10, v)
		S.update()
		local s = w.slice()
		T.eq(s.phase, "named", v); T.eq(s.train.price, price, v); T.eq(s.train.lead, "loco.mdl", v)
	end
	w.change(10, "fast@900 loco@5 coach@5")
	S.update()
	w.sell(10)
	S.update()
	T.eq(w.slice().given.price, 6100); T.eq(w.slice().train.lead, "loco.mdl")
end)

T.test("C3: a multiple unit with the same vehicle at its other end is not replaced", function()
	local w, S = named("emu@5 coach@5 emu@5r")
	w.change(10, "emu@900 coach@5 emu@5r")
	S.update()
	T.eq(w.slice().phase, "named")
	w.change(10, "emu@900 coach@5 emu@900r")
	S.update()
	T.eq(w.slice().phase, "choice")
end)

-- the display chosen, as text: "lead", "lead car" or "lead car, turned"
local function display(w)
	local d = w.slice().given.display
	return d.lead .. (d.car and " " .. d.car or "") .. (d.turned and ", turned" or "")
end

T.test("given up: what goes on display is chosen, of the train as it was before", function()
	for _, c in ipairs({
		{ "emu@5", nil, "emu.mdl" },
		{ "emu@5 coach@5 emu@5r", nil, "emu.mdl" },
		{ "loco@5 van@5 coach@5 coach@6", nil, "loco.mdl coach.mdl" },
		{ "loco@5 coach@5r", nil, "loco.mdl coach.mdl, turned" },
		{ "loco@5 coach@5", "fast@900 loco@5 coach@5", "loco.mdl coach.mdl" },
		-- its coaches gone by then
		{ "loco@5 coach@5", "loco@5 van@5", "loco.mdl van.mdl" },
		{ "loco@5 coach@5", "loco@5", "loco.mdl" },
	}) do
		for how, give in pairs({ sold = function(w) w.sell(10) end, replaced = function(w) w.change(10, "fast@950 van@950") end }) do
			local w, S = named(c[1])
			if c[2] then
				w.change(10, c[2])
				S.update()
			end
			T.eq(w.slice().given, nil)
			give(w)
			S.update()
			T.eq(w.slice().given.how, how); T.eq(display(w), c[3], c[1] .. " / " .. tostring(c[2]) .. " / " .. how)
		end
	end
end)

T.test("given up: seats that cannot be read: the lead and the vehicle beside it, nothing raises", function()
	for text, shown in pairs({ ["emu@5"] = "emu.mdl", ["loco@5 van@5 coach@5"] = "loco.mdl van.mdl" }) do
		local w, S = named(text)
		api.res.modelRep.get = function() error("no such model") end
		w.sell(10)
		S.update()
		T.eq(w.slice().phase, "choice"); T.eq(display(w), shown); T.eq(w.logsWith("failed"), 0)
	end
end)

T.test("the display stays as chosen when the vehicles' mod is gone afterwards", function()
	local w, S = named("loco@5 van@5 coach@5")
	w.sell(10)
	S.update()
	w.prices, w.seats = {}, {}
	S = session(w)
	S.months(3)
	T.eq(w.slice().phase, "choice"); T.eq(display(w), "loco.mdl coach.mdl")
end)

T.test("infinite money: the price is 0; no price at all: the last one read", function()
	local w, S = named()
	w.balance = nil
	w.sell(10)
	S.update()
	T.eq(w.slice().given.price, 0)
	w, S = named()
	w.prices = {}
	w.sell(10)
	S.update()
	T.eq(w.slice().given.price, 1200)
	w, S = named()
	w.prices["coach.mdl"] = -1
	w.sell(10)
	S.update()
	T.eq(w.slice().given.price, 1200, "a price below 0 is none")
end)

T.test("the heritage train's id used again at once: still sold", function()
	local w, S = named()
	w.sell(10)
	w.train(10, "loco@900 coach@900 coach@900")
	S.update()
	T.eq(w.slice().phase, "choice"); T.eq(w.slice().given.how, "sold")
end)

T.test("the heritage train unreadable for a while: nothing is decided", function()
	local w, S = named()
	-- the entity is there
	w.unread = 10
	S.update(30)
	T.eq(w.slice().phase, "named")
	-- and whether it is cannot be told
	w.noExists = true
	S.update(30)
	T.eq(w.slice().phase, "named")
	w.unread, w.noExists = nil, nil
	local kept = w.components[10].TRANSPORT_VEHICLE.transportVehicleConfig.vehicles
	w.components[10].TRANSPORT_VEHICLE.transportVehicleConfig.vehicles = nil
	S.update(30)
	T.eq(w.slice().phase, "named")
	w.components[10].TRANSPORT_VEHICLE.transportVehicleConfig.vehicles = kept
	S.update(30)
	T.eq(w.slice().phase, "named"); T.eq(#logic.parts(w.slice().train.parts), 3)
end)

T.test("the heritage train's reading raises and entityExists gives nil: no answer is no sale", function()
	local w, S = named()
	w.unread, w.existsNil = 10, true
	S.update(30)
	T.eq(w.slice().phase, "named")
end)

T.test("C4: a train short of ten years, or the second with them, is sold without a choice", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	w.train(11, "loco@6 coach@6")
	w.train(12, "loco@7 coach@7")
	local S = session(w)
	S.months(119)
	w.sell(12)
	S.months(1)
	T.eq(w.slice().phase, "named"); T.eq(w.slice().train.id, 10)
	S.months(12)
	T.eq(w.slice().months, nil, "the others are not counted any more")
	w.sell(11)
	S.update(10)
	T.eq(w.slice().phase, "named")
end)

T.test("C4: every phase is the same after a save and a load, and no other train starts it again", function()
	for _, phase in ipairs({ "named", "choice", "place", "placed", "forced" }) do
		local w, S = named()
		w.train(11, "loco@6 coach@6")
		if phase ~= "named" then
			w.sell(10)
			S.update()
			local root = w.state:get()
			root.f.heritage_train.phase = phase
			w.state:set(root)
		end
		S = session(w)
		S.months(130)
		T.eq(w.slice().phase, phase)
		w.sell(11)
		S.update(10)
		T.eq(w.slice().phase, phase); T.eq(w.slice().train.id, 10)
	end
end)

T.test("a load in the middle of a look: it goes on, every train counted once", function()
	local w = world()
	for id = 1, 12 do w.train(id, "loco@5 coach@5") end
	local S = session(w)
	S.months(5)
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	S.update(2)
	S = session(w)
	S.update(6)
	for id = 1, 12 do T.eq(months(w, id), 6, id) end
end)

T.test("another save loaded into the same workers: found after a few updates at most", function()
	local w, S = named(nil, nil, 1)
	local kept = w.state:get()
	w.sell(10)
	S.update()
	T.eq(w.slice().phase, "choice")
	w.state:set(kept) -- at the same time of the game, the train sold
	S.update(8)
	T.eq(w.slice().phase, "choice")
end)

T.test("C16: the line left or deleted afterwards: the same town and line name", function()
	local w, S = named()
	w.components[10].TRANSPORT_VEHICLE.line = 51
	S.months(3)
	w.components[10].TRANSPORT_VEHICLE.line = -1
	w.components[50] = {}
	w.names[50] = nil
	S.months(3)
	T.eq(w.slice().phase, "named")
	w.sell(10)
	S.update()
	T.eq(w.slice().phase, "choice"); T.eq(w.slice().train.lineName, "Line One"); T.eq(w.slice().train.townName, "Aytown")
end)

------------------------------------------------------------------------
-- what the petition tells of it: its years, names and day
------------------------------------------------------------------------

T.test("years: the months go on by the same rules once it is named, until it is on another line", function()
	local w, S = named()
	T.eq(w.slice().train.line, 50); T.eq(w.slice().train.months, 120)
	local tv = w.components[10].TRANSPORT_VEHICLE
	S.months(23)
	T.eq(w.slice().train.months, 143); T.eq(logic.years(w.slice().train), 11)
	S.months(1)
	T.eq(logic.years(w.slice().train), 12)
	-- in the depot, on no line, without seats: not counted, nothing lost
	tv.state = 0
	S.months(2)
	tv.state, tv.line = 1, -1
	S.months(2)
	tv.line, tv.config.capacities = 50, T.mock.userdata({ 0, 0 })
	S.months(2)
	T.eq(w.slice().train.months, 144)
	tv.config.capacities = T.mock.userdata({ 40, 0 })
	S.months(1)
	T.eq(w.slice().train.months, 145)
	-- another line: never again, back on its own line neither
	tv.line = 51
	S.months(1)
	tv.line = 50
	S.months(30)
	T.eq(w.slice().train.months, 145); T.eq(w.slice().phase, "named")
	T.eq(w.slice().train.lineName, "Line One")
end)

T.test("years: the same over saves and loads, each month once whatever the workers", function()
	local w, S = named(nil, nil, 5)
	for _ = 1, 12 do
		S = session(w, 5)
		S.months(1)
	end
	S.update(40)
	T.eq(w.slice().train.months, 132)
end)

T.test("years: a save from before they were kept begins at ten", function()
	local w = named()
	local s = w.state.data.f.heritage_train
	s.train.months, s.train.line, s.train.counted = nil, nil, nil
	T.eq(logic.years(s.train), 10)
	local S = session(w)
	S.months(12)
	T.eq(w.slice().train.months, 132); T.eq(w.slice().train.line, 50)
	for _, odd in ipairs({ "x", 0 / 0, math.huge, -5, {} }) do T.eq(logic.years({ months = odd }), 10, tostring(odd)) end
	T.eq(logic.years(nil), 10)
end)

T.test("its name: a multiple unit's own, else its lead's; kept from the day it was named", function()
	local w, S = named("emu@5 emu@6r", { mu = "emu.mu" })
	T.eq(w.slice().train.mu, "emu.mu"); T.eq(w.slice().train.name, "Emu Series")
	-- its mod taken out before the sale
	w.units, w.known = {}, {}
	w.sell(10)
	S.update()
	T.eq(w.slice().train.name, "Emu Series")
	w = named()
	T.eq(w.slice().train.mu, nil); T.eq(w.slice().train.name, "Old Loco")
	-- (an engine in front of it, of a unit of its own: not its name)
	w = world()
	w.train(10, "loco@5 coach@5")
	S = session(w)
	S.months(60)
	w.change(10, "emu@900 loco@5 coach@5")
	w.components[10].TRANSPORT_VEHICLE.transportVehicleConfig.muFileNames = T.mock.userdata({ "emu.mu" })
	S.months(60)
	T.eq(w.slice().train.lead, "loco.mdl"); T.eq(w.slice().train.mu, nil); T.eq(w.slice().train.name, "Old Loco")
end)

T.test("C16: given up, the day is kept; its line renamed or deleted later, the names stay", function()
	local w, S = named()
	S.months(26)
	w.sell(10)
	S.update()
	local d = w.slice().given.date
	T.eq(d.y, 1912); T.eq(d.m, 3); T.eq(d.d, 1)
	w.names[50], w.names[70] = "Other", "Else"
	w.components[50] = {}
	S.months(3)
	T.eq(w.slice().train.lineName, "Line One"); T.eq(w.slice().train.townName, "Aytown"); T.eq(logic.years(w.slice().train), 12)
end)

------------------------------------------------------------------------
-- off, test events, readout
------------------------------------------------------------------------

T.test("off in the settings: nothing runs, in either build", function()
	T.eitherBuild(function()
		for _, params in ipairs({ { heritage_train = 1 }, { dev_tests = 2, heritage_train = 1 } }) do
			local w = world(params)
			w.train(10, "loco@5 coach@5")
			local S = session(w)
			S.months(125)
			T.eq(w.slice(), nil); T.eq(#w.reads, 0); T.eq(w.lists, 0)
			T.eq(S.event("heritage_train.reset", {}), nil); T.eq(w.slice(), nil)
		end
	end)
end)

T.test("on, by default too: it runs without the test tools in either build, their events refused", function()
	T.eitherBuild(function()
		for _, params in ipairs({ {}, { heritage_train = 2 } }) do
			local w = world(params)
			w.train(10, "loco@5 coach@5")
			local S = session(w)
			S.months(20)
			T.eq(months(w, 10), 20)
			for _, e in ipairs({ { "add_months", { id = 10, months = 118 } }, { "reset", {} }, { "place", { lead = "loco.mdl" } } }) do
				T.eq(S.event("heritage_train." .. e[1], e[2]), nil, e[1])
			end
			T.eq(months(w, 10), 20); T.eq(w.slice().phase, "watch")
		end
	end)
end)

T.test("offered in the settings, on by default, with its texts, in either build", function()
	local G = dofile(T.root .. "/tools/generate.lua")
	local R, list = T.registry, T.registry.loadIndex().list
	T.eitherBuild(function()
		local there
		for _, p in ipairs(G.params(list)) do if p.key == R.paramKey("heritage_train") then there = p end end
		T.truthy(there, "no setting"); T.eq(there.defaultIndex, 1, "off by default")
		T.eq(select(2, G.modJson(list):gsub('"key": "' .. R.paramKey("heritage_train") .. '"', "")), 1)
		local sj = G.stringsJson(list)
		for _, key in ipairs({ R.STRING_PREFIX .. "heritage_train_name", R.STRING_PREFIX .. "heritage_train_tip",
			R.stringKey("heritage_train", "place_name"), R.stringKey("heritage_train", "place_desc") }) do
			T.eq(select(2, sj:gsub('"' .. key .. '"', "")), 13, key)
		end
	end)
end)

T.test("a save played on with the feature off, then on again: not counted there, goes on from the months kept", function()
	local w = world()
	w.train(10, "loco@5 coach@5")
	local S = session(w)
	S.months(10)
	local on = w.modParams
	w.modParams = { dev_tests = 2, heritage_train = 1 }
	S = session(w)
	S.months(24)
	w.modParams = on
	T.eq(months(w, 10), 10)
	S = session(w)
	S.update(5)
	T.eq(months(w, 10), 11, "this month")
end)

T.test("a state that cannot be read: nothing is done", function()
	local w = named()
	w.sell(10)
	local get = w.state.get
	w.state.get = function() error("unreadable") end
	local S = session(w)
	S.update(5)
	T.eq(S.event("heritage_train.reset", {}), nil)
	w.state.get = get
	T.eq(w.slice().phase, "named"); T.eq(w.logsWith("was given up"), 0)
end)

T.test("test events: months added, also in the middle of a look; back to the start", function()
	local w = world()
	for id = 1, 7 do w.train(id, "loco@5 coach@5") end
	local S = session(w)
	S.months(1)
	T.eq(S.event("heritage_train.add_months", { id = "3", months = 100 }), true)
	T.eq(months(w, 3), 101)
	w.gameTime = (math.floor(w.gameTime / MONTH) + 1) * MONTH
	S.update(2)
	S.event("heritage_train.add_months", { id = 3, months = 10 }) -- read already
	S.event("heritage_train.add_months", { id = 7, months = 50 }) -- not yet
	S.update(5)
	T.eq(months(w, 3), 112); T.eq(months(w, 7), 52)
	for _, p in ipairs({ {}, { id = 99, months = 5 }, { id = 3 }, { id = "x", months = 1 }, 7 }) do
		T.eq(S.event("heritage_train.add_months", p), nil)
	end
	T.eq(S.event("heritage_train.add_months", nil), nil)
	S.months(8)
	T.eq(w.slice().phase, "named")
	T.eq(S.event("heritage_train.add_months", { id = 3, months = 5 }), nil, "not counted any more")
	T.eq(S.event("heritage_train.reset", {}), true)
	S.months(1)
	T.eq(w.slice().phase, "watch"); T.eq(w.slice().train, nil)
	S.months(1)
	T.eq(months(w, 3), 1)
end)

T.test("readout: the slice, each train's months and why it is left out, the time; nothing changed", function()
	local readout = require(ROOT .. "readout.lua").readout
	local w = world()
	api.engine.system.gameScriptSystem = { getEntityForGameScript = function() return 500 end }
	w.components[500] = { GAME_SCRIPT = setmetatable({}, { __index = function(_, k) if k == "state" then return w.state:get() end end }) }
	T.truthy(readout().why, "nothing saved yet")
	local perf = require "hummer_age_of_mobility::/core/perf.lua"
	local us = 0
	perf._reset()
	perf._setClock(function() us = us + 250 return us end)
	w.train(1, "loco@1 van@1", { seats = 0 })
	w.train(2, "emu@1", { modes = { [16] = true } })
	w.train(4, "loco@1 coach@1", { own = false })
	w.train(5, "loco@9 coach@9")
	local depot = w.train(6, "loco@9 coach@9")
	w.train(7, "loco@9 coach@9", { line = -1 })
	local S = session(w)
	S.months(2)
	depot.state = 0
	local before = w.slice()
	local r = readout()
	T.eq(r.phase, "watch"); T.eq(r.left, 0); T.eq(r.month, 1900 * 12 + 2)
	local by = {}
	for _, t in ipairs(r.trains) do by[t.id] = t end
	T.eq(by[1].why, "freight"); T.eq(by[2].why, "lightrail"); T.eq(by[4].why, "notOwn"); T.eq(by[7].why, "noLine")
	T.eq(by[5].why, nil); T.eq(by[5].months, 2); T.eq(by[6].why, "depot"); T.eq(by[6].months, 2)
	T.eq(w.slice().months, before.months, "nothing written")
	perf._setClock(nil)
	perf._reset()
	T.truthy(r.look and r.look.n > 0 and r.look.maxMs >= r.look.meanMs and r.look.meanMs > 0)
	T.eq(readout({ trains = false }).trains, nil)
	S.months(118)
	r = readout()
	T.eq(r.phase, "named"); T.eq(r.trains, nil); T.eq(r.train.now, "same"); T.eq(#r.train.parts, 2)
	w.sell(5)
	T.eq(readout().train.now, "sold")
	S.update()
	r = readout()
	T.eq(r.phase, "choice"); T.eq(r.given.price, 1100); T.eq(r.train.townName, "Aytown")
	T.eq(r.given.display.lead, "loco.mdl"); T.eq(r.given.display.car, "coach.mdl"); T.eq(r.given.display.turned, false)
end)
