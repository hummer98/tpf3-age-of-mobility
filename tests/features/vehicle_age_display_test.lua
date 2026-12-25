-- vehicle_aging's age in vanilla's windows (D-20261216-12): vanilla's
-- vehicle_util.getMinPurchaseTimeAndLifespan (the oldest part of the
-- consist) is wrapped in the GUI so the statistics table, the line window
-- and UI Overhaul's rows read the age of the powered part the ageing card
-- shows; vanilla's answer whenever the consist cannot be narrowed to its
-- powered parts, the feature is off or anything fails.
local T = ...

local model = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"
local display = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"

local GY = 1000

local function part(purchase, lifespan, powered, mdl, raw)
	return { purchase = purchase, lifespan = lifespan, rawLifespan = raw or lifespan, powered = powered, model = mdl }
end

------------------------------------------------------------------------
-- U1 displayPart
------------------------------------------------------------------------

T.test("U1 displayPart: the powered part whose lifespan ends first, its place in the consist", function()
	-- a new locomotive and six old wagons past their lifespan: the locomotive
	local parts = { part(39 * GY, 35 * GY, true, 1) }
	for i = 2, 7 do parts[i] = part(0, 35 * GY, false, 2) end
	local d = model.displayPart(parts)
	T.eq(d.index, 1); T.eq(d.purchase, 39 * GY); T.eq(d.lifespan, 35 * GY); T.eq(d.model, 1)
	-- two locomotives (5 and 37 years old at 40, one lifespan) and a wagon:
	-- the 37-year one
	parts = { part(35 * GY, 35 * GY, true, 1), part(3 * GY, 35 * GY, true, 1), part(0, 35 * GY, false, 2) }
	d = model.displayPart(parts)
	T.eq(d.index, 2); T.eq(d.purchase, 3 * GY)
	-- lifespans differ: the smaller purchase + lifespan, not the older part
	parts = { part(0, 40 * GY, true, 1), part(5 * GY, 30 * GY, true, 3) }
	d = model.displayPart(parts)
	T.eq(d.index, 2); T.eq(d.lifespan, 30 * GY)
	-- the same end: the first
	parts = { part(10 * GY, 30 * GY, true, 1), part(0, 40 * GY, true, 3) }
	T.eq(model.displayPart(parts).index, 1)
	-- a bus: itself
	d = model.displayPart({ part(2 * GY, 15 * GY, true, 9) })
	T.eq(d.index, 1); T.eq(d.purchase, 2 * GY); T.eq(d.lifespan, 15 * GY)
end)

T.test("U1 displayPart: nil (vanilla's) when the consist cannot be narrowed to powered parts", function()
	local why
	-- wagons only
	T.eq(model.displayPart({ part(0, 35 * GY, false), part(0, 35 * GY, false) }), nil)
	_, why = model.displayPart({ part(0, 35 * GY, false) })
	T.eq(why, "no powered part with a lifespan")
	-- one part whose power is unknown
	T.eq(model.displayPart({ part(30 * GY, 35 * GY, true), part(0, 35 * GY, nil) }), nil)
	_, why = model.displayPart({ part(30 * GY, 35 * GY, true), part(0, 35 * GY, nil) })
	T.eq(why, "powered unknown")
	-- no powered part with a lifespan (nil or 0: a placeholder, a model without one)
	T.eq(model.displayPart({ part(0, nil, true, 1, 1000), part(0, 35 * GY, false) }), nil)
	T.eq(model.displayPart({ part(0, 0, true), part(0, 35 * GY, false) }), nil)
	-- empty, nil, odd
	_, why = model.displayPart({})
	T.eq(why, "not readable")
	T.eq(model.displayPart(nil), nil)
	T.eq(model.displayPart("x"), nil)
	T.eq(model.displayPart({ 7, "x" }), nil)
	-- a purchase that is not a number
	T.eq(model.displayPart({ part("x", 35 * GY, true) }), nil)
	T.eq(model.displayPart({ part(0 / 0, 35 * GY, true) }), nil)
end)

------------------------------------------------------------------------
-- U2 the same part as the card's bar
------------------------------------------------------------------------

local function tr(k) return ({ card_title = "t", card_bar = "{1}/{2}", card_cost_tip = "c",
	card_pollution_tip = "p", card_noise_tip = "n", card_renew = "r", card_bar_tip = "b", card_bar_tip_unpowered = "u" })[k] end
local function fill(s, ...) local x = { ... } return (s:gsub("{(%d)}", function(i) return tostring(x[tonumber(i)]) end)) end

local SETS = {
	{ part(39 * GY, 35 * GY, true, 1), part(0, 35 * GY, false), part(0, 35 * GY, false) },
	{ part(35 * GY, 35 * GY, true, 1), part(3 * GY, 35 * GY, true, 1), part(0, 35 * GY, false) },
	{ part(0, 40 * GY, true, 1), part(5 * GY, 30 * GY, true, 3) },
	{ part(10 * GY, 30 * GY, true, 1), part(0, 40 * GY, true, 3) },
	{ part(2 * GY, 15 * GY, true, 9) },
	{ part(0, 35 * GY, false), part(0, 35 * GY, false) },
	{ part(30 * GY, 35 * GY, true), part(0, 35 * GY, nil) },
	{ part(0, nil, true, 1, 1000), part(0, 35 * GY, false) },
	{ part(0, 0, true), part(10 * GY, 35 * GY, false) },
	{ part(5 * GY, 35 * GY, false), part(0, 30 * GY, false) },
}

-- the bar's part as vehicleView chose it before displayPart existed (the
-- loop the function had): the regression's reference
local function oldBarIndex(parts, now)
	local first, left
	for _, p in ipairs(model.agingParts(parts)) do
		local buy, life = type(p) == "table" and tonumber(p.purchase) or nil, type(p) == "table" and tonumber(p.lifespan) or nil
		if buy and buy == buy and life and life > 0 then
			local l = buy + life - now
			if not left or l < left then left, first = l, p end
		end
	end
	if not first then return nil end
	for i, p in ipairs(parts) do if p == first then return i end end
end

T.test("U2: displayPart is the bar's part at any time; where it is nil the bar is as before", function()
	for si, parts in ipairs(SETS) do
		local d = model.displayPart(parts)
		-- before the lifespan, at it, past it
		for _, now in ipairs({ 20 * GY, 35 * GY, 60 * GY }) do
			local v = model.vehicleView({ parts = parts, now = now, yMs = GY }, tr, fill)
			local old = oldBarIndex(parts, now)
			T.eq(v and v.bar.vehicle.index, old, "set " .. si .. " at " .. now .. ": the bar as before")
			if d then T.eq(v.bar.vehicle.index, d.index, "set " .. si .. " at " .. now) end
		end
	end
end)

------------------------------------------------------------------------
-- U3 vanillaPart
------------------------------------------------------------------------

T.test("U3 vanillaPart: vanilla's rule, the oldest part, the shorter lifespan on a tie, placeholders by their model", function()
	-- a new locomotive before old wagons: the first old wagon
	local parts = { part(39 * GY, 35 * GY, true, 1), part(0, 35 * GY, false, 2), part(0, 35 * GY, false, 2) }
	local v = model.vanillaPart(parts)
	T.eq(v.index, 2); T.eq(v.purchase, 0); T.eq(v.lifespan, 35 * GY); T.eq(v.model, 2)
	-- all the same: the first
	v = model.vanillaPart({ part(GY, 35 * GY, true, 1), part(GY, 35 * GY, false, 2) })
	T.eq(v.index, 1)
	-- the same purchase: the shorter lifespan (rawLifespan, as vanilla's getLifespan)
	v = model.vanillaPart({ part(GY, 35 * GY, true, 1), part(GY, 20 * GY, false, 2) })
	T.eq(v.index, 2); T.eq(v.lifespan, 20 * GY)
	-- a placeholder (lifespan nil for the ageing, 1 s in its model) counts by its model's value
	v = model.vanillaPart({ part(GY, 35 * GY, true, 1), part(GY, nil, true, 7, 1000) })
	T.eq(v.index, 2); T.eq(v.lifespan, 1000)
	-- nothing readable
	T.eq(model.vanillaPart({}), nil)
	T.eq(model.vanillaPart(nil), nil)
	T.eq(model.vanillaPart({ part("x", 1, true) }), nil)
end)

T.test("displayReadout: vanilla's and AoM's parts, which is used and why", function()
	local r = model.displayReadout({ part(39 * GY, 35 * GY, true, 1), part(0, 35 * GY, false, 2) })
	T.eq(r.used, "aom"); T.eq(r.why, nil)
	T.eq(r.aom.index, 1); T.eq(r.vanilla.index, 2)
	r = model.displayReadout({ part(0, 35 * GY, false, 2) })
	T.eq(r.used, "vanilla"); T.eq(r.aom, nil); T.eq(r.why, "no powered part with a lifespan")
	T.eq(r.vanilla.index, 1)
	r = model.displayReadout(nil)
	T.eq(r.used, "vanilla"); T.eq(r.why, "not readable"); T.eq(r.vanilla, nil)
end)

------------------------------------------------------------------------
-- U4 / U5 the wrap
------------------------------------------------------------------------

-- models: id -> { lifespan s (vanilla's), powered }
local MODELS = { [1] = { 35, true }, [2] = { 35, false }, [3] = { 20, true }, [4] = { 35, nil } }

-- a consist as the engine hands it: { { model, purchase } ... }
local function tv(list)
	local vehicles = {}
	for i, p in ipairs(list) do vehicles[i] = { purchaseTime = p[2], part = { modelId = p[1] } } end
	return { transportVehicleConfig = { vehicles = vehicles } }
end

-- vanilla's vehicle_util (gui/line_vehicle_mgmt/vehicle_util.tl 32-54 and
-- 297-315, build 40462) on the fake models; getAge reads the table's
-- getMinPurchaseTimeAndLifespan at each call, as vanilla's does
local function fakeUtil(world)
	local u = {}
	u.getLifespan = function(id) return MODELS[id][1] * 1000 end
	u.getMinPurchaseTimeAndLifespan = function(t)
		local vs = t.transportVehicleConfig.vehicles
		assert(#vs > 0)
		local minP, minL = vs[1].purchaseTime, u.getLifespan(vs[1].part.modelId)
		for i = 2, #vs do
			local l = u.getLifespan(vs[i].part.modelId)
			if vs[i].purchaseTime < minP or (vs[i].purchaseTime == minP and l < minL) then minP, minL = vs[i].purchaseTime, l end
		end
		return { minP, minL }
	end
	u.getAge = function(e)
		local pl = u.getMinPurchaseTimeAndLifespan(world.tv[e])
		local now = world.now
		local remaining = nil
		if now < pl[1] + pl[2] then remaining = "left " .. (pl[1] + pl[2] - now) end
		return { age = "age " .. (now - pl[1]), purchaseTime = pl[1], timeRemaining = remaining }
	end
	return u
end

-- the parts reader: { purchase, lifespan, rawLifespan, powered, model }
local function fakeParts()
	return { partsOf = function(t)
		local out = {}
		for i, v in ipairs(t.transportVehicleConfig.vehicles) do
			local m = MODELS[v.part.modelId]
			out[i] = { purchase = v.purchaseTime, lifespan = m[1] * 1000, rawLifespan = m[1] * 1000, powered = m[2], model = v.part.modelId }
		end
		return out
	end }
end

local function harness(enabled)
	package.loaded["hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"] = nil
	local D = require "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"
	local world = { now = 40000, tv = {} }
	local util = fakeUtil(world)
	local lines = {}
	local function say(l) lines[#lines + 1] = l end
	local deps = { util = util, enabled = enabled, parts = fakeParts(), model = model }
	return { D = D, world = world, util = util, orig = util.getMinPurchaseTimeAndLifespan, lines = lines, say = say, deps = deps }
end

local function count(lines, needle)
	local n = 0
	for _, l in ipairs(lines) do if l:find(needle, 1, true) then n = n + 1 end end
	return n
end

T.test("U4: wrapped, a new locomotive's consist answers the locomotive; getAge follows through the table", function()
	local h = harness(true)
	h.D.install(h.deps, h.say)
	T.eq(count(h.lines, "[AgeOfMobility] vehicle_aging: vanilla's vehicle ages follow the powered vehicles"), 1)
	T.truthy(not rawequal(h.util.getMinPurchaseTimeAndLifespan, h.orig), "wrapped")
	-- a locomotive bought at 39 s and wagons at 0 (35 s lifespans)
	h.world.tv[1] = tv({ { 1, 39000 }, { 2, 0 }, { 2, 0 } })
	local r = h.util.getMinPurchaseTimeAndLifespan(h.world.tv[1])
	T.eq(r[1], 39000); T.eq(r[2], 35000)
	-- vanilla's getAge, unchanged, reads the wrapped function from the table
	local a = h.util.getAge(1)
	T.eq(a.purchaseTime, 39000)
	T.eq(a.age, "age 1000")
	T.eq(a.timeRemaining, "left 34000", "the locomotive's, not \"lifetime reached\"")
	-- vanilla's answer: the old wagon
	T.eq(h.orig(h.world.tv[1])[1], 0)
	local s = h.D.report()
	T.eq(s.installed, true); T.eq(s.on, true)
	T.eq(s.calls, 2); T.eq(s.aom, 2); T.eq(s.errors, 0)
end)

T.test("U4: the cases U1 gives nil answer vanilla's own values", function()
	local h = harness(true)
	h.D.install(h.deps, h.say)
	local cases = {
		-- wagons only
		{ { 2, 0 }, { 2, 5000 } },
		-- a part whose power is unknown
		{ { 1, 39000 }, { 4, 0 } },
	}
	for i, c in ipairs(cases) do
		local t = tv(c)
		local got, want = h.util.getMinPurchaseTimeAndLifespan(t), h.orig(t)
		T.eq(got[1], want[1], "case " .. i); T.eq(got[2], want[2], "case " .. i)
	end
	local s = h.D.report()
	T.eq(s.vanilla["no powered part with a lifespan"], 1)
	T.eq(s.vanilla["powered unknown"], 1)
	T.eq(s.aom, 0)
	-- vanilla's assert on an empty consist stays vanilla's
	T.raises(function() h.util.getMinPurchaseTimeAndLifespan(tv({})) end)
end)

T.test("U4: a failing or broken read answers vanilla's; one line per kind; errors counted", function()
	local h = harness(true)
	h.deps.parts = { partsOf = function() error("boom") end }
	h.D.install(h.deps, h.say)
	local t = tv({ { 1, 39000 }, { 2, 0 } })
	for _ = 1, 3 do
		local r = h.util.getMinPurchaseTimeAndLifespan(t)
		T.eq(r[1], 0); T.eq(r[2], 35000)
	end
	T.eq(count(h.lines, "boom"), 1, "one line for the kind")
	T.eq(h.D.report().errors, 3)
	-- an answer that is not a part: vanilla's, a line of its own kind
	h = harness(true)
	h.deps.model = { displayPart = function() return { purchase = "x", lifespan = 1 } end }
	h.D.install(h.deps, h.say)
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0)
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0)
	T.eq(h.D.report().errors, 2)
	T.eq(count(h.lines, "after an error"), 1)
end)

T.test("U5: off, unreadable settings, no module or function: nothing wrapped, one line each", function()
	local h = harness(false)
	h.D.install(h.deps, h.say)
	T.truthy(rawequal(h.util.getMinPurchaseTimeAndLifespan, h.orig), "off: base's function")
	T.eq(count(h.lines, "vanilla's vehicle ages left as vanilla's: off"), 1)
	T.eq(h.D.report().installed, false); T.eq(h.D.report().reason, "off")
	h = harness(nil)
	h.D.install(h.deps, h.say)
	T.truthy(rawequal(h.util.getMinPurchaseTimeAndLifespan, h.orig), "unreadable: base's function")
	T.eq(count(h.lines, "left as vanilla's: settings not readable"), 1)
	h = harness(true)
	h.deps.util = nil
	h.D.install(h.deps, h.say)
	T.eq(count(h.lines, "left as vanilla's: vehicle_util not loaded"), 1)
	for _, bad in ipairs({ false, 5 }) do
		h = harness(true)
		h.util.getMinPurchaseTimeAndLifespan = bad or nil
		h.D.install(h.deps, h.say)
		T.eq(h.util.getMinPurchaseTimeAndLifespan, bad or nil)
		T.eq(count(h.lines, "left as vanilla's: function missing"), 1)
	end
	-- nothing at all: no error
	h.D.install(nil, h.say)
	h.D.install({}, h.say)
end)

T.test("U5: installed twice: wrapped once; the mark's switch is read at every call (a later load's settings)", function()
	local h = harness(true)
	h.D.install(h.deps, h.say)
	local wrapped = h.util.getMinPurchaseTimeAndLifespan
	h.D.install(h.deps, h.say)
	T.truthy(rawequal(h.util.getMinPurchaseTimeAndLifespan, wrapped), "not wrapped again")
	local t = tv({ { 1, 39000 }, { 2, 0 } })
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 39000)
	-- a later prepare with the feature off: vanilla's answers from then on
	h.deps.enabled = false
	h.D.install(h.deps, h.say)
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0)
	T.eq(h.D.report().on, false)
	T.eq(h.D.report().vanilla.off, 1)
	-- and on again
	h.deps.enabled = true
	h.D.install(h.deps, h.say)
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 39000)
	T.eq(count(h.lines, "follow the powered vehicles"), 3, "a line per prepare")
	T.eq(count(h.lines, "left as vanilla's: off"), 1)
end)

T.test("onFromGameState: core.on of the saved state; nil when nothing is recorded", function()
	T.eq(display.onFromGameState({ core = { on = { vehicle_aging = true } } }), true)
	T.eq(display.onFromGameState({ core = { on = { price_index = true } } }), false)
	T.eq(display.onFromGameState({ core = { on = {} } }), nil)
	T.eq(display.onFromGameState({ core = {} }), nil)
	T.eq(display.onFromGameState(nil), nil)
	T.eq(display.onFromGameState("x"), nil)
end)

------------------------------------------------------------------------
-- U6 the parts' read (parts.lua)
------------------------------------------------------------------------

T.test("U6 parts.lua: the same parts as vehicle_aging read; rawLifespan from the model, placeholders too", function()
	local w = T.mock.world()
	local lifespans = { [1] = 35, [2] = 35, [3] = 1, [5] = 0 }
	local names = { [1] = "::/vehicle/train/loco.mdl", [2] = "::/vehicle/waggon/w.mdl",
		[3] = "::/placeholders/missing_rail_vehicle.mdl" }
	local vparts = { [1] = { landVehicle = { engines = { { power = 4200 } } } }, [2] = { landVehicle = { engines = {} } },
		[3] = { landVehicle = { engines = {} } }, [5] = { landVehicle = { engines = { { power = 100 } } } } }
	local gets = 0
	api.res.modelRep = {
		get = function(id)
			gets = gets + 1
			if lifespans[id] == nil then error("no model") end
			local md = { maintenance = { lifespan = lifespans[id] } }
			for k, v in pairs(vparts[id] or {}) do md[k] = v end
			return { metadata = md }
		end,
		getName = function(id)
			if id == 5 then error("no name") end
			return names[id]
		end,
	}
	local P = require "hummer_age_of_mobility::/features/vehicle_aging/parts.lua"
	local r = P.new()
	local list = { { purchaseTime = 100, maintenanceState = 0.5, part = { modelId = 1 } },
		{ purchaseTime = 0, maintenanceState = 0.7, part = { modelId = 2 } },
		{ purchaseTime = 50, part = { modelId = 3 } },
		{ purchaseTime = 60, part = { modelId = 5 } },
		{ purchaseTime = 70, part = { modelId = 99 } } }
	local parts = r.partsOf({ transportVehicleConfig = { vehicles = T.mock.userdata(list) } })
	T.eq(#parts, 5)
	T.eq(parts[1].purchase, 100); T.eq(parts[1].lifespan, 35000); T.eq(parts[1].rawLifespan, 35000)
	T.eq(parts[1].powered, true); T.eq(parts[1].state, 0.5); T.eq(parts[1].model, 1)
	T.eq(parts[2].powered, false); T.eq(parts[2].lifespan, 35000)
	-- a placeholder: no lifespan to age by, its model's 1 s for vanilla's rule
	T.eq(parts[3].lifespan, nil); T.eq(parts[3].rawLifespan, 1000)
	-- a name that cannot be read: a real model; lifespan 0: none
	T.eq(parts[4].lifespan, nil); T.eq(parts[4].rawLifespan, 0); T.eq(parts[4].powered, true)
	-- a model that cannot be read
	T.eq(parts[5].lifespan, nil); T.eq(parts[5].rawLifespan, nil); T.eq(parts[5].powered, nil)
	-- the models are read once per reader
	local before = gets
	r.partsOf({ transportVehicleConfig = { vehicles = T.mock.userdata(list) } })
	T.eq(gets, before, "cached")
	-- odd input
	T.eq(#r.partsOf(nil), 0)
	T.eq(#r.partsOf({}), 0)
end)

------------------------------------------------------------------------
-- U7 the GUI's prepare (age_display.script.lua, age_display.res.lua)
------------------------------------------------------------------------

local SCRIPT = T.root .. "/content/features/vehicle_aging/age_display.script.lua"

-- age_display.script.lua as the GUI loads it. params: what getModParams
-- gives ("none": no getModParams, "raise": it raises); gameOn: core.on of
-- the saved state (nil: no game script state)
local function loadScript(params, gameOn, fail)
	package.loaded["hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"] = nil
	local world = { now = 40000, tv = {} }
	local util = fakeUtil(world)
	local orig = util.getMinPurchaseTimeAndLifespan
	local env = setmetatable({}, { __index = _G })
	local lines = {}
	env.log = { message = function(l) lines[#lines + 1] = l end }
	local config = {}
	if params == "raise" then config.getModParams = function() error("not here") end
	elseif params ~= "none" then config.getModParams = function() return params end end
	env.api = { engine = { config = config }, type = { ComponentType = { GAME_SCRIPT = "GS" } } }
	if gameOn ~= nil then
		env.api.engine.system = { gameScriptSystem = { getEntityForGameScript = function() return 700 end } }
		env.api.engine.getComponent = function(e, t)
			T.eq(e, 700); T.eq(t, "GS")
			return { state = { core = { on = gameOn } } }
		end
	end
	env.ug_require = function(name)
		if fail then error("cannot load " .. name) end
		if name == "::/gui/line_vehicle_mgmt/vehicle_util.tl" then return util end
		error("no " .. name)
	end
	assert(loadfile(SCRIPT, "t", env))()
	local ok, err = pcall(env.data().prepare, {})
	T.truthy(ok, "prepare raised: " .. tostring(err))
	return { util = util, orig = orig, lines = lines, env = env, world = world }
end

T.test("U7 prepare: wraps only with the feature on; unreadable settings or off leave vanilla's", function()
	local on = loadScript({ hummer_age_of_mobility = { vehicle_aging = 2 } })
	T.truthy(not rawequal(on.util.getMinPurchaseTimeAndLifespan, on.orig), "on: wrapped")
	T.eq(count(on.lines, "follow the powered vehicles (params)"), 1)
	local off = loadScript({ hummer_age_of_mobility = { vehicle_aging = 1 } })
	T.truthy(rawequal(off.util.getMinPurchaseTimeAndLifespan, off.orig), "off")
	T.eq(count(off.lines, "left as vanilla's: off"), 1)
end)

T.test("U7 prepare: the saved state's switch when the params cannot be read", function()
	local on = loadScript("none", { vehicle_aging = true })
	T.truthy(not rawequal(on.util.getMinPurchaseTimeAndLifespan, on.orig), "on in the game script")
	T.eq(count(on.lines, "follow the powered vehicles (saved state)"), 1)
	local off = loadScript("raise", { price_index = true })
	T.truthy(rawequal(off.util.getMinPurchaseTimeAndLifespan, off.orig), "off in the game script")
	T.eq(count(off.lines, "left as vanilla's: off (saved state)"), 1)
	-- the params win over the saved state
	local p = loadScript({ hummer_age_of_mobility = { vehicle_aging = 1 } }, { vehicle_aging = true })
	T.truthy(rawequal(p.util.getMinPurchaseTimeAndLifespan, p.orig))
end)

T.test("U7 prepare: a failure never leaves it (one line)", function()
	local h = loadScript({ hummer_age_of_mobility = {} }, nil, true)
	T.truthy(rawequal(h.util.getMinPurchaseTimeAndLifespan, h.orig))
	T.eq(#h.lines, 1)
	T.truthy(h.lines[1]:find("left as vanilla's", 1, true), h.lines[1])
end)

T.test("U7 res: a react-replacement-config pointing at the script's prepare", function()
	local env = {}
	assert(loadfile(T.root .. "/content/features/vehicle_aging/age_display.res.lua", "t", env))()
	local r = env.data()
	T.eq(r.type, "react-replacement-config")
	T.eq(r.data.filePath, "hummer_age_of_mobility::/features/vehicle_aging/age_display.script")
	T.eq(r.data.doReplaceFn, "prepare")
	T.truthy(io.open(SCRIPT), "the script is there")
end)

------------------------------------------------------------------------
-- the switch read later (deferred): neither the params nor the saved
-- state readable at prepare
------------------------------------------------------------------------

local display_mod = "hummer_age_of_mobility::/features/vehicle_aging/age_display.lua"

T.test("deferred prepare: unreadable at prepare wraps with the switch open; vanilla's answers until it is read", function()
	for _, params in ipairs({ "none", "raise", {}, { hummer_age_of_mobility = {} } }) do
		local h = loadScript(params, {})
		T.truthy(not rawequal(h.util.getMinPurchaseTimeAndLifespan, h.orig), "wrapped, switch open")
		T.eq(count(h.lines, "vanilla's vehicle ages: switch deferred"), 1)
		T.eq(count(h.lines, "follow the powered vehicles"), 0)
		T.eq(count(h.lines, "left as vanilla's"), 0)
		local t = tv({ { 1, 39000 }, { 2, 0 } })
		T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0, "vanilla's while open")
		local r = package.loaded[display_mod].report()
		T.eq(r.pending, true); T.eq(r.deferred, true); T.eq(r.source, "deferred"); T.eq(r.vanilla.pending, 1)
	end
end)

T.test("deferred: read again at a call, the params first; on is AoM's from then on", function()
	local h = loadScript("none", {})
	local D = package.loaded[display_mod]
	local t = tv({ { 1, 39000 }, { 2, 0 } })
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0)
	-- the params become readable (on)
	h.env.api.engine.config.getModParams = function() return { hummer_age_of_mobility = { vehicle_aging = 2 } } end
	local got
	for _ = 1, D.RETRY_CALLS + 1 do got = h.util.getMinPurchaseTimeAndLifespan(t)[1] end
	T.eq(got, 39000, "AoM's once read")
	T.eq(count(h.lines, "follow the powered vehicles (deferred, params)"), 1)
	local r = D.report()
	T.eq(r.pending, false); T.eq(r.on, true); T.eq(r.source, "params"); T.eq(r.deferred, true)
	-- decided: not read again (the params turning off later change nothing)
	h.env.api.engine.config.getModParams = function() return { hummer_age_of_mobility = { vehicle_aging = 1 } } end
	for _ = 1, 2 * D.RETRY_CALLS do h.util.getMinPurchaseTimeAndLifespan(t) end
	T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 39000)
	T.eq(#h.lines, 2)
end)

T.test("deferred: the saved state's off keeps vanilla's for good; reads are spaced out", function()
	local h = loadScript("none", {})
	local D = package.loaded[display_mod]
	local reads = 0
	h.env.api.engine.config.getModParams = function() reads = reads + 1 error("not yet") end
	local t = tv({ { 1, 39000 }, { 2, 0 } })
	for _ = 1, D.RETRY_CALLS * 3 do h.util.getMinPurchaseTimeAndLifespan(t) end
	T.truthy(reads <= 3 + 1, "spaced: " .. reads .. " reads for " .. D.RETRY_CALLS * 3 .. " calls")
	T.truthy(reads >= 2, "read again: " .. reads)
	-- the game script records its switches: off
	h.env.api.engine.getComponent = function() return { state = { core = { on = { price_index = true } } } } end
	for _ = 1, D.RETRY_CALLS + 1 do h.util.getMinPurchaseTimeAndLifespan(t) end
	T.eq(count(h.lines, "left as vanilla's: off (deferred, saved state)"), 1)
	local r = D.report()
	T.eq(r.pending, false); T.eq(r.on, false); T.eq(r.source, "saved state")
	-- on later: still vanilla's (decided)
	h.env.api.engine.config.getModParams = function() return { hummer_age_of_mobility = { vehicle_aging = 2 } } end
	for _ = 1, 2 * D.RETRY_CALLS do T.eq(h.util.getMinPurchaseTimeAndLifespan(t)[1], 0) end
end)

T.test("deferred: a reader that raises counts as not read; without a reader unreadable leaves vanilla's", function()
	package.loaded[display_mod] = nil
	local D = require(display_mod)
	local world = { now = 40000, tv = {} }
	local util = fakeUtil(world)
	local lines = {}
	D.install({ util = util, enabled = nil, readEnabled = function() error("boom") end, parts = fakeParts(), model = model },
		function(l) lines[#lines + 1] = l end)
	local t = tv({ { 1, 39000 }, { 2, 0 } })
	for _ = 1, D.RETRY_CALLS * 2 do T.eq(util.getMinPurchaseTimeAndLifespan(t)[1], 0) end
	T.eq(D.report().pending, true)
	T.eq(D.report().errors, 0)
end)
