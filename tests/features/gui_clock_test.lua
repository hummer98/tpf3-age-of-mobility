-- Every feature whose gui.update ticks on core/clock.lua: with base's clock
-- (api.util.getApplicationTime) its tick comes at once, not again within
-- its interval however many frames pass, again after it, and on every
-- frame when frames come slower than the interval (by time, not by a
-- frame count that stretches with a low frame rate).
local T = ...

-- the event a feature's tick fires, or (price_index, transit_subsidy, which
-- fire none) its look: each look reads the calendar date once
local CASES = {
	{ id = "cargo_freshness", seconds = 2, event = "cargo_freshness.tick" },
	{ id = "express_fare", seconds = 2, event = "express_fare.tick" },
	{ id = "industry_upgrades", seconds = 2, event = "industry_upgrades.tick" },
	{ id = "prosperity_xp", seconds = 3, event = "prosperity_xp.tick" },
	{ id = "vehicle_aging", seconds = 2, event = "vehicle_aging.tick" },
	-- its own tick only while vehicle_aging is off (not loaded here)
	{ id = "vehicle_lifespans", seconds = 2, event = "vehicle_aging.tick" },
	{ id = "price_index", seconds = 2, look = true },
	-- off and hidden (D-20261126-21): switched on as a param would
	{ id = "transit_subsidy", seconds = 2, look = true, params = { transit_subsidy = 2 } },
}

for _, c in ipairs(CASES) do
	-- a hidden feature runs only with its mark taken off (registry.options)
	local function run(fn) return c.params and T.unhiding(c.id, fn) or fn end
	T.test(c.id .. ": the GUI tick every " .. c.seconds .. " s by base's clock, also at a low frame rate", run(function()
		local w = T.mock.world()
		if c.params then w.modParams = c.params end
		local t = 1000
		local n = 0
		api.util.getApplicationTime = function() return t end
		api.gui = { fireReactEvent = function(name) if name == c.event then n = n + 1 end end }
		if c.look then
			api.engine.util.getCalendarDate = function() n = n + 1 return nil end
		end
		local s = T.worker(c.id, w)
		local function frame() s.guiUpdate(nil, w.state, w.guiState) end
		frame()
		T.eq(n, 1, "at once")
		-- 60 frames a second for just under the interval: 100+ frames, no tick
		for _ = 1, c.seconds * 60 - 1 do
			t = t + 1 / 60
			frame()
		end
		T.eq(n, 1, "not within " .. c.seconds .. " s")
		t = 1000 + c.seconds
		frame()
		T.eq(n, 2, "after " .. c.seconds .. " s")
		-- one frame per interval: a tick on each
		for _ = 1, 3 do
			t = t + c.seconds
			frame()
		end
		T.eq(n, 5, "one frame each " .. c.seconds .. " s")
		api.gui = nil
	end))
end
