local T = ...

-- aom_store.open / close / state: the test events that open vanilla's
-- vehicle shop for a depot through its own "buyVehicles"
-- (vehicle_emissions/store_test.lua), for the frames of an automated
-- in-game test of the shop's noise and pollution rows. Base's modules,
-- react and the window API are stubs; nothing of the game runs.

local store = require "hummer_age_of_mobility::/features/vehicle_emissions/store_test.lua"

-- base's react as far as store_test.lua uses it: joins run by hand (one
-- queued from a join waits for the next runJoins, the same frame in the
-- game: see the module), events recorded, an order of calls kept
local function fakeReact(order)
	local R = { joins = {}, fired = {} }
	R.enqueueJoin = function(fn) R.joins[#R.joins + 1] = fn end
	R.fireEvent = function(_target, name, p)
		R.fired[#R.fired + 1] = { name = name, p = p }
		if order then order[#order + 1] = "fire " .. name end
	end
	R.runJoins = function()
		local list = R.joins
		R.joins = {}
		for _, fn in ipairs(list) do fn() end
	end
	return R
end

local function switch(on)
	local refused = {}
	return { guiOn = function() return on end, refuse = function(what) refused[#refused + 1] = what end, refused = refused }
end

-- a world with a rail depot 38521 (in / out nodes), a tram depot 38530, a depot 38600 without
-- nodes (no modes), a depot 38700 of two carriers, and 600 (no depot);
-- the stubs of base's vehicle_util, vehicle_store_util and the shop's
-- recipe, and a window API that records its calls in order
local function setup()
	local w = T.mock.world()
	store._reset()
	api.type.enum.Carrier = { ROAD = 0, RAIL = 1, TRAM = 2, AIR = 3, WATER = 4 }
	api.type.enum.TransportMode = { TRAIN = 7, ELECTRIC_TRAIN = 8 }
	w.add(38521, "VEHICLE_DEPOT", { filterTags = { "europe" }, modes = { [7] = true, [8] = true }, carrier = 1 })
	w.add(38530, "VEHICLE_DEPOT", { filterTags = {}, modes = { [9] = true }, carrier = 2 })
	w.add(38600, "VEHICLE_DEPOT", { filterTags = {}, modes = {}, carrier = 1 })
	w.add(38700, "VEHICLE_DEPOT", { filterTags = {}, modes = { [7] = true }, carrier = nil })
	w.add(600, "TOWN_BUILDING", {})
	local order = {}
	local STORE = { recipe = "VehicleStoreWindow" }
	local mods = {
		vehicleUtil = {
			getDepotCarrier = function(d) return api.engine.getComponent(d, "VEHICLE_DEPOT").carrier end,
			getDepotTransportModes = function(d) return api.engine.getComponent(d, "VEHICLE_DEPOT").modes end,
		},
		storeUtil = { getDepotFilterTags = function(d) return api.engine.getComponent(d, "VEHICLE_DEPOT").filterTags end },
		storeWindow = { VehicleStoreWindow = STORE },
	}
	local W = { removed = {}, added = 0 }
	W.api = {
		removeAllWindows = function(r) W.removed[#W.removed + 1] = r; order[#order + 1] = "remove" end,
		-- never to be called: the entry point adds the shop
		addWindow = function() W.added = W.added + 1 end,
		addSingletonWindow = function() W.added = W.added + 1 end,
	}
	local deps = { windowApi = function() return W.api end, modules = function() return mods end }
	-- the purchase paths of the game: nothing here may reach them
	local cmds = 0
	api.cmd.sendCommand = function() cmds = cmds + 1 end
	api.gui = { camera = { followEntity = function() end } }
	return { w = w, order = order, STORE = STORE, mods = mods, W = W, deps = deps, cmds = function() return cmds end }
end

-- one open run to its fire: the join, the steps, the fire's join
local function openAndRun(s, R, p)
	local taken = store.open(R, switch(true), p, s.deps)
	R.runJoins()
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	R.runJoins()
	return taken
end

T.test("request: depot read as a whole id; nil, empty, a carrier alone and not-numbers refused with why", function()
	T.eq(store.request({ depot = 38521 }).depot, 38521)
	T.eq(store.request({ depot = "38521" }).depot, 38521, "a number in a string")
	T.eq(store.request({ depot = 38521.0 }).depot, 38521, "a float id back from the save data")
	local _, why = store.request(nil)
	T.truthy(why:find("no params", 1, true))
	_, why = store.request("38521")
	T.truthy(why:find("no params", 1, true))
	_, why = store.request({})
	T.eq(why, "no depot given")
	_, why = store.request({ carrier = "RAIL" })
	T.truthy(why:find("a carrier alone cannot open the shop", 1, true), why)
	for _, bad in ipairs({ "abc", "", {}, true, -1, 1.5, 0 / 0, math.huge }) do
		local r, w2 = store.request({ depot = bad })
		T.eq(r, nil, "refused: " .. tostring(bad))
		T.truthy(w2:find("not an id", 1, true), w2)
	end
end)

T.test("toId: an integer where the Lua has them", function()
	local id = store.toId(38521.0)
	T.eq(id, 38521)
	if math.tointeger then T.eq(math.type(id), "integer") end
	T.eq(store.toId("12"), 12)
	T.eq(store.toId(nil), nil)
end)

T.test("open: dev_tests off: refused with the switch's line, nothing queued or fired", function()
	local s = setup()
	local R = fakeReact()
	local sw = switch(false)
	T.eq(store.open(R, sw, { depot = 38521 }, s.deps), false)
	T.eq(#R.joins, 0); T.eq(#R.fired, 0)
	T.eq(sw.refused[1], store.EV_OPEN)
	T.eq(store.close(R, sw, s.deps), false)
	T.eq(#R.joins, 0)
	T.eq(sw.refused[2], store.EV_CLOSE)
	T.eq(store.state(), nil)
end)

T.test("open: the param built as the line manager does, the id an integer, onClose closes the shop, buyCallback sends nothing", function()
	local s = setup()
	local R = fakeReact()
	T.eq(openAndRun(s, R, { depot = "38521" }), true)
	T.eq(#R.fired, 1)
	local f = R.fired[1]
	T.eq(f.name, "buyVehicles", "vanilla's entry point")
	local p = f.p
	T.eq(p.depot, 38521)
	if math.tointeger then T.eq(math.type(p.depot), "integer") end
	T.eq(p.carrier, 1)
	T.eq(p.transportModes[7], true); T.eq(p.transportModes[8], true)
	T.eq(p.filterTags[1], "europe")
	T.eq(p.openedFromEOW, false)
	T.eq(p.title, "Buy Vehicles At e38521")
	T.eq(type(p.onClose), "function")
	T.eq(p.getFirstStopToSendTo, nil)
	T.eq(p.onAccepted, nil, "the shop's own Apply is the entry point's")
	-- the ×: the shop's windows only
	local before = #s.W.removed
	p.onClose()
	T.eq(#s.W.removed, before + 1); T.eq(s.W.removed[#s.W.removed], s.STORE)
	T.eq(store.state().phase, "closed"); T.eq(store.state().closedBy, "x")
	-- vanilla's buy callback: counted, no command
	p.buyCallback({ { 99, 1 } })
	T.eq(s.cmds(), 0)
	T.eq(store.state().buys, 1)
	T.eq(s.W.added, 0, "never added by AoM")
	T.eq(s.w.logsWith("store_test: buyVehicles fired: depot 38521, carrier RAIL"), 1)
end)

T.test("open: the open shop is closed first, the event fired only some steps later", function()
	local s = setup()
	local R = fakeReact(s.order)
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	T.eq(#s.order, 0, "nothing before the join")
	R.runJoins()
	T.eq(s.order[1], "remove"); T.eq(#R.fired, 0, "not fired in the close's join")
	T.eq(store.state().phase, "closing")
	T.truthy(store.state().waiting)
	-- the steps before WAIT_STEPS queue nothing
	for _ = 1, store.WAIT_STEPS - 1 do store.step(R) end
	T.eq(#R.joins, 0)
	store.step(R)
	T.eq(#R.joins, 1)
	R.runJoins()
	T.eq(s.order[1], "remove"); T.eq(s.order[2], "fire buyVehicles"); T.eq(#s.order, 2)
	T.eq(store.state().phase, "fired"); T.eq(store.state().fired, true)
	T.eq(store._job(), nil)
	-- no job: a step does nothing
	store.step(R)
	T.eq(#R.joins, 0)
end)

T.test("open: a second open while the first waits: only the second fires", function()
	local s = setup()
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	R.runJoins()
	store.step(R)
	store.open(R, switch(true), { depot = 38530 }, s.deps)
	R.runJoins()
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	R.runJoins()
	T.eq(#R.fired, 1)
	T.eq(R.fired[1].p.depot, 38530, "the newer ask's depot")
	T.eq(R.fired[1].p.carrier, 2)
	T.eq(store.state().seq, 2)
	T.eq(#s.W.removed, 2, "each open closes first")
end)

T.test("open: not a depot, no modes, no single carrier, no window API: failed with why, nothing fired", function()
	for _, c in ipairs({
		{ depot = 600, why = "is not a vehicle depot" },
		{ depot = 9999, why = "is not a vehicle depot" },
		{ depot = 38600, why = "has no transport modes" },
		{ depot = 38700, why = "has no single carrier" },
	}) do
		local s = setup()
		local R = fakeReact()
		openAndRun(s, R, { depot = c.depot })
		T.eq(#R.fired, 0, tostring(c.depot))
		T.eq(#s.W.removed, 0, "nothing closed for a refused depot")
		T.eq(store.state().phase, "failed")
		T.truthy(store.state().error:find(c.why, 1, true), store.state().error)
		T.eq(s.w.logsWith("store_test: open failed: depot " .. c.depot), 1)
	end
	local s = setup()
	s.deps.windowApi = function() return nil end
	local R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	T.eq(#R.fired, 0)
	T.truthy(store.state().error:find("no window API", 1, true))
	-- base's modules not there (ug_require raises)
	s = setup()
	s.deps.modules = function() error("module not found") end
	R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	T.eq(#R.fired, 0)
	T.truthy(store.state().error:find("base's shop modules not read", 1, true))
end)

T.test("open: a param refused at once: one line, no join", function()
	local s = setup()
	local R = fakeReact()
	T.eq(store.open(R, switch(true), nil, s.deps), false)
	T.eq(store.open(R, switch(true), {}, s.deps), false)
	T.eq(store.open(R, switch(true), { depot = "x" }, s.deps), false)
	T.eq(#R.joins, 0)
	T.eq(s.w.logsWith("store_test: open ignored"), 3)
end)

T.test("open: fireEvent raising: failed, its error kept", function()
	local s = setup()
	local R = fakeReact()
	R.fireEvent = function() error("boom") end
	openAndRun(s, R, { depot = 38521 })
	T.eq(store.state().phase, "failed"); T.eq(store.state().fired, false)
	T.truthy(store.state().error:find("boom", 1, true))
end)

T.test("close: the shop's windows only, a waiting open dropped, the record marked", function()
	local s = setup()
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	R.runJoins()
	T.eq(store.close(R, switch(true), s.deps), true)
	T.eq(store._job(), nil)
	R.runJoins()
	T.eq(#s.W.removed, 2); T.eq(s.W.removed[2], s.STORE)
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	R.runJoins()
	T.eq(#R.fired, 0, "the dropped open does not fire")
	T.eq(store.state().closedBy, "event")
end)

T.test("close: sent before the open's join ran: nothing opens afterwards", function()
	local s = setup()
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	store.close(R, switch(true), s.deps)
	R.runJoins()
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	R.runJoins()
	T.eq(#R.fired, 0)
	T.eq(store._job(), nil)
	T.eq(store.state().closedBy, "event")
end)

T.test("open: two opens whose joins run in one frame: only the second closes and fires", function()
	local s = setup()
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	store.open(R, switch(true), { depot = 38530 }, s.deps)
	R.runJoins()
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	R.runJoins()
	T.eq(#R.fired, 1)
	T.eq(R.fired[1].p.depot, 38530, "the newer ask's depot")
	T.eq(store.state().seq, 2)
end)

T.test("state: closing and waiting shown before the fire", function()
	local s = setup()
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	R.runJoins()
	local l = store.line()
	T.truthy(l:find("phase closing (waiting for its step), fired -", 1, true), l)
end)

T.test("state: a line with or without an open, and after one", function()
	local s = setup()
	T.eq(store.report(), "store test state: no open asked in this Lua state")
	local R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	local l = store.report()
	T.truthy(l:find("seq 1, depot 38521, carrier RAIL, phase fired, fired true", 1, true), l)
	T.truthy(l:find("buy callbacks 0, error none", 1, true), l)
	T.eq(s.w.logsWith("store_test: store test state: seq 1"), 1)
end)

T.test("waiting: told true while an open waits, false once it fired, was closed or failed", function()
	local s = setup()
	local told = {}
	s.deps.setWaiting = function(on) told[#told + 1] = on end
	local R = fakeReact()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	T.eq(#told, 0, "not before the join")
	R.runJoins()
	T.eq(told[1], true)
	for _ = 1, store.WAIT_STEPS do store.step(R) end
	T.eq(told[2], false, "the step that fires ends the wait")
	R.runJoins()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	R.runJoins()
	T.eq(told[3], true)
	store.close(R, switch(true), s.deps)
	T.eq(told[4], false, "a close ends it")
	-- an open waiting, replaced by one that fails: the wait ends too
	R.runJoins()
	store.open(R, switch(true), { depot = 38521 }, s.deps)
	R.runJoins()
	T.eq(told[#told], true)
	store.open(R, switch(true), { depot = 600 }, s.deps)
	R.runJoins()
	T.eq(told[#told], false)
	T.eq(store.state().phase, "failed")
end)

T.test("onClose of an older open does not touch the newer record", function()
	local s = setup()
	local R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	local oldParam = R.fired[1].p
	openAndRun(s, R, { depot = 38530 })
	T.eq(store.state().phase, "fired")
	oldParam.onClose()
	T.eq(store.state().seq, 2)
	T.eq(store.state().phase, "fired", "the newer open's record kept")
	T.eq(store.state().closedBy, nil)
	-- the newer one's buys are its own
	oldParam.buyCallback({ { 1, 1 } })
	T.eq(store.state().buys, 0)
end)

T.test("close with no open asked: the shop's windows closed, no record made", function()
	local s = setup()
	local R = fakeReact()
	T.eq(store.close(R, switch(true), s.deps), true)
	R.runJoins()
	T.eq(#s.W.removed, 1); T.eq(s.W.removed[1], s.STORE)
	T.eq(store.state(), nil)
	T.eq(s.w.logsWith("store close failed"), 0)
end)

T.test("close after the shop fired: phase closed, closed by event", function()
	local s = setup()
	local R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	T.eq(store.state().phase, "fired")
	store.close(R, switch(true), s.deps)
	R.runJoins()
	T.eq(store.state().phase, "closed"); T.eq(store.state().closedBy, "event")
end)

T.test("title: the depot's id when its name cannot be read", function()
	local s = setup()
	api.engine.util.getEntityName = function() error("std::exception") end
	local R = fakeReact()
	openAndRun(s, R, { depot = 38521 })
	T.eq(R.fired[1].p.title, "Buy Vehicles At 38521")
end)

T.test("open: base's modules without the shop window recipe: failed with why, the wait ended", function()
	for _, sw in ipairs({ false, {} }) do
		local s = setup()
		s.mods.storeWindow = sw or nil
		local told = {}
		s.deps.setWaiting = function(on) told[#told + 1] = on end
		local R = fakeReact()
		openAndRun(s, R, { depot = 38521 })
		T.eq(#R.fired, 0); T.eq(#s.W.removed, 0)
		T.eq(store.state().phase, "failed")
		T.truthy(store.state().error:find("shop window recipe not read", 1, true), store.state().error)
		T.eq(told[#told], false)
		T.eq(store.hasJob(), false)
	end
end)
