-- A test event, sent by hand only (an outside tool's `event`, a react
-- event): open vanilla's vehicle shop (VehicleStoreWindow, "Buy") for a
-- depot, so a frame taken by an automated in-game test (e2e) shows the
-- detail table with AoM's noise and pollution rows (shop.lua), in each
-- language and font size. An e2e test sends no clicks or keys
-- (D-20261117-35), and the outside tool cannot reach the shop: a depot
-- with a maintenance pool opens its own window, a depot with vehicles in
-- it the line manager's list (e2e #78, 2026-12-09).
--   aom_store.open  { depot = <a VEHICLE_DEPOT entity> }
--   aom_store.close (no params): the shop's windows closed, nothing else
--   aom_store.state (no params): one log line of the last open (M.line)
-- Only with the development test tools on (dev_tests/switch.lua), except
-- aom_store.state, which only logs what this Lua state holds.
--
-- The depot is required: the shop's list is filtered by the transport
-- modes and filter tags vanilla reads from the depot (manager_window.tl
-- openVehicleDepot: vehicle_util.getDepotCarrier / getDepotTransportModes,
-- vehicle_store_util.getDepotFilterTags), and vehicle_store_window.tl
-- indexes param.transportModes for an air or water carrier (2804), so a
-- carrier alone would need modes made up here.
--
-- How it opens: through vanilla's own entry point, the "buyVehicles"
-- event (vehicle_store_window.tl 5096, VehicleStoreEntryPoint, always
-- mounted), with the param built here in Lua as the line manager builds
-- it (manager_window.tl 7391-7455). Never by addWindow of our own: the
-- entry point removes and adds the window itself, and a window removed
-- and added again by a mod in one go crashed before (Enhanced Vehicle
-- Store, "stolen component id"). An open shop is closed first and the
-- event fired on a later step, as the line manager does (its onStep fires
-- "buyVehicles" after openVehicleDepot): a shop still open is reused with
-- its first carrier and filter (seen with BHP). A join queued from a
-- join runs in the same frame (react.lua makePendingAndDoExecute loops
-- until none is pending), hence the button's step (M.step).
-- Nothing is bought here: buyCallback only counts its calls, and the
-- shop's own Buy / Apply (onAccepted, HandleVehicleChanges) are vanilla's,
-- never called from here. The close is the shop's windows only
-- (removeAllWindows(VehicleStoreWindow)), never closeAllWindows.
-- Pure: base's modules come through deps (ug_require by default), the
-- game API is read only in the joins (main thread), never in a step.
local M = {}

M.EV_OPEN = "aom_store.open"
M.EV_CLOSE = "aom_store.close"
M.EV_STATE = "aom_store.state"
-- vanilla's entry point event (vehicle_store_window.tl 5096)
M.EV_BUY = "buyVehicles"
-- steps between the close and the open (the line manager waits one)
M.WAIT_STEPS = 2
-- the title vanilla gives the shop (manager_window.tl openVehicleDepot)
M.TITLE = "Buy Vehicles At {name}"

local function say(msg)
	local f = log and log.message or print
	pcall(f, "[AgeOfMobility] store_test: " .. msg)
end
M.say = say

-- a whole entity id >= 0 from a number or a numeric string, as an integer
-- where the Lua has them (an id back from the GUI save data can come as
-- a float: the remote tool converts its manager's ids with math.tointeger); nil otherwise
function M.toId(v)
	if type(v) == "string" then v = tonumber(v) end
	if type(v) ~= "number" or v ~= v or v < 0 or v == math.huge or v % 1 ~= 0 then return nil end
	return math.tointeger and math.tointeger(v) or v
end

-- the event's params as asked: { depot = id } or nil and why
function M.request(p)
	if type(p) ~= "table" then return nil, "no params (depot)" end
	if p.depot == nil then
		if p.carrier ~= nil then
			return nil, "a carrier alone cannot open the shop: give depot (its modes and filter tags come from the depot)"
		end
		return nil, "no depot given"
	end
	local id = M.toId(p.depot)
	if id == nil then return nil, "not an id: " .. tostring(p.depot):sub(1, 32) end
	return { depot = id }
end

-- what this Lua state holds: the last open (nil: none yet), the job
-- waiting for its step, the number of the last one
local last = nil
local job = nil
local seq = 0

-- base's modules, read in a join (main thread)
local function defaultModules()
	return {
		vehicleUtil = ug_require "::/gui/line_vehicle_mgmt/vehicle_util.tl",
		storeUtil = ug_require "::/gui/line_vehicle_mgmt/vehicle_store_util.tl",
		storeWindow = ug_require "::/gui/line_vehicle_mgmt/vehicle_store_window.tl",
	}
end

-- the caller told whether an open waits for its steps (deps.setWaiting)
local function waiting(deps, on)
	if type(deps) == "table" and type(deps.setWaiting) == "function" then pcall(deps.setWaiting, on) end
end

local function windowOf(deps)
	local ok, w = pcall(deps.windowApi)
	if ok and type(w) == "table" then return w end
	return nil, ok and "no window container" or tostring(w)
end

-- the api.type.enum.Carrier name of a value (the value itself when unknown)
local function carrierName(c)
	local ok, name = pcall(function()
		for k, v in pairs(api.type.enum.Carrier) do if v == c then return k end end
	end)
	return ok and name or tostring(c)
end

local function title(depot)
	local okN, name = pcall(api.engine.util.getEntityName, depot)
	if not okN or type(name) ~= "string" then name = tostring(depot) end
	local okT, text = pcall(function() return _(M.TITLE) end)
	if not okT or type(text) ~= "string" then text = M.TITLE end
	return (text:gsub("{name}", function() return name end))
end

local function now()
	local ok, t = pcall(os.time)
	return ok and t or nil
end

-- main thread. The param of "buyVehicles" for a depot, as the line
-- manager builds it, or nil and why. rec: the open's record (its close
-- and buys are counted there).
function M.buildParam(mods, depot, rec, deps)
	local vd = api.engine.getComponent(depot, api.type.ComponentType.VEHICLE_DEPOT)
	if vd == nil then return nil, "entity " .. tostring(depot) .. " is not a vehicle depot" end
	local carrier = mods.vehicleUtil.getDepotCarrier(depot)
	if carrier == nil then return nil, "depot " .. tostring(depot) .. " has no single carrier" end
	local modes = mods.vehicleUtil.getDepotTransportModes(depot)
	-- vanilla gives {} for a depot without in / out nodes, where its line
	-- manager never opens a shop
	-- an error here goes to the caller's line as it is (not read as none)
	local n = 0
	for _, on in pairs(modes) do if on then n = n + 1 end end
	if n == 0 then return nil, "depot " .. tostring(depot) .. " has no transport modes (no in / out nodes)" end
	local storeWindow = mods.storeWindow
	return {
		title = title(depot),
		depot = depot,
		carrier = carrier,
		transportModes = modes,
		filterTags = mods.storeUtil.getDepotFilterTags(depot),
		openedFromEOW = false,
		onLocate = function()
			pcall(function() api.gui.camera.followEntity(depot, true) end)
		end,
		-- the shop's ×: for "buyVehicles" the entry point leaves the close
		-- to the caller (vehicle_store_window.tl 5112; without it the ×
		-- did nothing, BHP 2026-11-30)
		onClose = function()
			local w, why = windowOf(deps)
			local ok, err = false, why
			if w then ok, err = pcall(w.removeAllWindows, storeWindow.VehicleStoreWindow) end
			if last == rec then rec.phase, rec.closedBy = "closed", "x" end
			if not ok then say("store close failed (x): " .. tostring(err)) end
		end,
		-- vanilla calls it after its own Buy bought (HandleVehicleChanges):
		-- counted, nothing sent (a test buys nothing of its own)
		buyCallback = function()
			rec.buys = rec.buys + 1
		end,
	}
end

-- deps: { windowApi = fn -> base's WindowAPI, modules = fn -> { vehicleUtil,
-- storeUtil, storeWindow } (nil: ug_require), setWaiting = fn(on) (nil:
-- none): told true when an open waits for its steps, false when it fired
-- or was dropped, so the button registers its step only meanwhile }.
-- guiOn / refuse: the development test tools' switch. react: base's react
-- module. Returns whether the open was taken (the rest goes in a join).
function M.open(react, devTests, p, deps)
	if not devTests.guiOn() then
		devTests.refuse(M.EV_OPEN)
		return false
	end
	local req, why = M.request(p)
	if not req then
		say("open ignored: " .. why)
		return false
	end
	seq = seq + 1
	local rec = { seq = seq, depot = req.depot, phase = "asked", at = now(), buys = 0 }
	last, job = rec, nil
	react.enqueueJoin(function()
		local function fail(err)
			rec.phase, rec.error = "failed", tostring(err)
			say("open failed: depot " .. tostring(rec.depot) .. ": " .. rec.error)
			-- an earlier open's wait dropped by this one ends here too
			if job == nil then waiting(deps, false) end
		end
		local okM, mods = pcall(deps.modules or defaultModules)
		if not okM or type(mods) ~= "table" then return fail("base's shop modules not read: " .. tostring(mods)) end
		-- read below outside a pcall: missing, it fails here with its line
		if type(mods.storeWindow) ~= "table" or mods.storeWindow.VehicleStoreWindow == nil then
			return fail("base's shop window recipe not read")
		end
		local okP, param, whyP = pcall(M.buildParam, mods, rec.depot, rec, deps)
		if not okP then return fail(param) end
		if not param then return fail(whyP) end
		rec.carrier, rec.title = carrierName(param.carrier), param.title
		local w, whyW = windowOf(deps)
		if not w then return fail("no window API: " .. tostring(whyW)) end
		-- the shop open now (ours or the player's) goes first
		local okC, errC = pcall(w.removeAllWindows, mods.storeWindow.VehicleStoreWindow)
		if not okC then return fail("the open shop not closed: " .. tostring(errC)) end
		-- a newer open, or a close, came before this join: drop it
		if last ~= rec or rec.cancelled then return end
		rec.phase = "closing"
		job = { rec = rec, steps = 0, deps = deps, fire = function()
			local okF, errF = pcall(react.fireEvent, nil, M.EV_BUY, param)
			rec.fired = okF
			-- "fired": the entry point raised nothing; whether the shop shows
			-- is the frame's to tell
			if okF then
				rec.phase = "fired"
				say("buyVehicles fired: depot " .. tostring(rec.depot) .. ", carrier " .. tostring(rec.carrier))
			else
				fail("buyVehicles not fired: " .. tostring(errF))
			end
		end }
		waiting(deps, true)
	end, "aom_store.open")
	return true
end

-- the AoM button's step: the waiting open fired M.WAIT_STEPS steps after
-- its close, from a join (the main thread). No game API here.
function M.step(react)
	local j = job
	if not j then return end
	j.steps = j.steps + 1
	if j.steps < M.WAIT_STEPS then return end
	job = nil
	waiting(j.deps, false)
	react.enqueueJoin(function()
		if last == j.rec and not j.rec.cancelled then j.fire() end
	end, "aom_store.fire")
end

-- the shop's windows closed (and a waiting open dropped). Returns whether
-- it was taken.
function M.close(react, devTests, deps)
	if not devTests.guiOn() then
		devTests.refuse(M.EV_CLOSE)
		return false
	end
	job = nil
	waiting(deps, false)
	local rec = last
	-- an open whose join has not run yet must not open after this close
	if rec then rec.cancelled = true end
	react.enqueueJoin(function()
		local ok, err = pcall(function()
			local mods = (deps.modules or defaultModules)()
			local w, why = windowOf(deps)
			if not w then error("no window API: " .. tostring(why)) end
			w.removeAllWindows(mods.storeWindow.VehicleStoreWindow)
		end)
		if ok then
			if rec and last == rec and rec.phase ~= "failed" then rec.phase, rec.closedBy = "closed", "event" end
		else
			say("store close failed: " .. tostring(err))
		end
	end, "aom_store.close")
	return true
end

-- the last open as plain data (a copy), nil when none
function M.state()
	if not last then return nil end
	local out = {}
	for k, v in pairs(last) do out[k] = v end
	out.waiting = job ~= nil and job.rec == last or nil
	return out
end

local function stamp(t)
	if not t then return "-" end
	local ok, d = pcall(os.date, "!%Y-%m-%dT%H:%M:%SZ", t)
	return ok and d or tostring(t)
end

-- the state's log line (the time in UTC, as the game log's)
function M.line()
	local s = M.state()
	if not s then return "store test state: no open asked in this Lua state" end
	return string.format("store test state: seq %d, depot %s, carrier %s, phase %s%s, fired %s, at %s, closed by %s, buy callbacks %d, error %s",
		s.seq, tostring(s.depot), tostring(s.carrier or "-"), s.phase, s.waiting and " (waiting for its step)" or "",
		s.fired == nil and "-" or tostring(s.fired), stamp(s.at),
		tostring(s.closedBy or "-"), s.buys, tostring(s.error or "none"))
end

-- aom_store.state: the line logged and returned
function M.report()
	local l = M.line()
	say(l)
	return l
end

-- for tests
-- whether an open waits for its steps: the button's own state may be a
-- render behind (it only asks for one), so its step is registered on this
function M.hasJob() return job ~= nil end

function M._job() return job end
function M._reset() last, job, seq = nil, nil, 0 end

return M
