-- core/clock.lua: the GUI's clock (api.util.getApplicationTime) and the
-- ticker the features' gui.update ask "due now?"; and no other content
-- file reads the clock itself
local T = ...

local clock = require "hummer_age_of_mobility::/core/clock.lua"

local function withApi(a, fn)
	local saved = _G.api
	_G.api = a
	local ok, err = pcall(fn)
	_G.api = saved
	if not ok then error(err, 0) end
end

T.test("now: api.util's seconds; nil without api, without api.util, when it raises or answers no number", function()
	withApi({ util = { getApplicationTime = function() return 12.5 end } }, function()
		T.eq(clock.now(), 12.5)
	end)
	withApi(nil, function() T.eq(clock.now(), nil) end)
	withApi({}, function() T.eq(clock.now(), nil) end)
	withApi({ util = {} }, function() T.eq(clock.now(), nil) end)
	withApi({ util = { getApplicationTime = function() error("not on this thread") end } }, function()
		T.eq(clock.now(), nil)
	end)
	withApi({ util = { getApplicationTime = function() return "12" end } }, function()
		T.eq(clock.now(), nil)
	end)
end)

T.test("now: api.gui.util is not asked (base's API has no util under api.gui)", function()
	local asked = 0
	withApi({ gui = { util = { getApplicationTime = function() asked = asked + 1 return 5 end } } }, function()
		T.eq(clock.now(), nil)
	end)
	T.eq(asked, 0)
	withApi({ util = { getApplicationTime = function() return 7 end }, gui = { util = { getApplicationTime = function() return 5 end } } }, function()
		T.eq(clock.now(), 7)
	end)
end)

T.test("ticker by the clock: due at once, then after the seconds however many frames came between", function()
	local t = 100
	withApi({ util = { getApplicationTime = function() return t end } }, function()
		local tick = clock.ticker(2, 120)
		local due, at = tick()
		T.eq(due, true); T.eq(at, 100)
		-- 120 fps for just under 2 s: not due, even past 120 frames
		local n = 0
		for _ = 1, 119 * 2 do
			t = t + 1 / 120
			if tick() then n = n + 1 end
		end
		T.truthy(t < 102)
		T.eq(n, 0, "within the 2 s")
		t = 102
		due, at = tick()
		T.eq(due, true); T.eq(at, 102)
		-- low fps: one frame every 2 s is due on every frame (the interval
		-- does not stretch to 120 frames)
		for i = 1, 3 do
			t = t + 2
			T.eq(tick(), true, "slow frame " .. i)
		end
		-- the time went back (a load): due again at once
		t = 50
		T.eq(tick(), true)
		t = 51
		T.eq(tick(), false)
	end)
end)

T.test("ticker without a clock: by frames, on the frames-th call (or the first and every frames-th with firstFrame)", function()
	withApi({ util = {} }, function()
		local tick = clock.ticker(2, 120)
		local hits = {}
		for i = 1, 360 do
			local due, at = tick()
			T.eq(at, nil)
			if due then hits[#hits + 1] = i end
		end
		T.eq(table.concat(hits, ","), "120,240,360")
		local first = clock.ticker(2, 60, { firstFrame = true })
		hits = {}
		for i = 1, 121 do if first() then hits[#hits + 1] = i end end
		T.eq(table.concat(hits, ","), "1,61,121")
	end)
end)

T.test("ticker: one clock read per call; a clock that comes back ticks by time again", function()
	local t, reads = nil, 0
	withApi({ util = { getApplicationTime = function() reads = reads + 1 return t end } }, function()
		local tick = clock.ticker(2, 3)
		T.eq(tick(), false); T.eq(tick(), false); T.eq(tick(), true)
		T.eq(reads, 3)
		t = 10
		T.eq(tick(), true)
		t = 11
		T.eq(tick(), false)
	end)
end)

-- outside a git checkout there is nothing to list: the scan is skipped
local function contentLuaFiles()
	local p = io.popen('cd "' .. T.root .. '" && git ls-files -- content 2>/dev/null')
	if not p then return nil end
	local out = {}
	for line in p:lines() do if line:match("%.lua$") then out[#out + 1] = line end end
	p:close()
	return out
end

T.test("no content file but core/clock.lua reads getApplicationTime (comments aside)", function()
	local files = contentLuaFiles()
	if not files or #files == 0 then
		print("SKIP clock scan: not a git checkout")
		return
	end
	local bad = {}
	for _, path in ipairs(files) do
		if path ~= "content/core/clock.lua" then
			local f = assert(io.open(T.root .. "/" .. path, "r"))
			local n = 0
			for line in f:lines() do
				n = n + 1
				local code = line:gsub("%-%-.*$", "")
				if code:find("getApplicationTime", 1, true) then bad[#bad + 1] = path .. ":" .. n end
			end
			f:close()
		end
	end
	T.eq(table.concat(bad, " "), "")
end)
