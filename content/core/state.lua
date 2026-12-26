-- Game script state shared by all features.
--
-- update and handleEvent run in whichever worker Lua state the engine picks
-- (the mechanics probe saw Sim Pool 5, 16, 13, ... within one session), so
-- module locals are per worker, not per load. Everything that must survive
-- between calls lives in the engine state, which holds one table:
--   { core = { on = {id = true}, subs = {name = true} }, f = { [id] = slice }, v = { [id] = stateVersion } }
-- One wrapper per engine call: the table is read on first use only (a
-- frequent event that touches no state costs no copy) and written back
-- once at the end, only if a feature called set.
local perf = require "hummer_age_of_mobility::/core/perf.lua"

-- timeWrite: set by a feature that counts its own writes: the next write of
-- the game script's state is timed into writeUs (us; nil without a clock).
-- Else no clock is read here
local M = {}

local function ensure(root)
	root.core = type(root.core) == "table" and root.core or {}
	root.core.on = type(root.core.on) == "table" and root.core.on or {}
	root.core.subs = type(root.core.subs) == "table" and root.core.subs or {}
	root.f = type(root.f) == "table" and root.f or {}
	root.v = type(root.v) == "table" and root.v or {}
	return root
end

-- A feature gets a copy of its slice: the whole table is written back when
-- any feature calls set, so changes made in place would otherwise be saved
-- or not depending on what the other features did in the same call.
local function deepcopy(v)
	if type(v) ~= "table" then return v end
	local out = {}
	for k, x in pairs(v) do out[k] = deepcopy(x) end
	return out
end
M.deepcopy = deepcopy

local W = {}
W.__index = W

-- engineState: the state the engine passes (get/set). readOnly: the game
-- state as the GUI sees it, never written.
function M.new(engineState, readOnly)
	return setmetatable({ engine = engineState, readOnly = readOnly == true, data = nil, dirty = false, broken = false }, W)
end

function W:root()
	if self.data then return self.data end
	local ok, d = pcall(function() return self.engine:get() end)
	if not ok then
		-- writing back after a failed read would replace every feature's
		-- saved data with empty tables, so this call never writes
		self.broken = true
		d = nil
	end
	self.data = ensure(type(d) == "table" and d or {})
	return self.data
end

function W:markDirty()
	if not self.readOnly then self.dirty = true end
end

-- whether two values hold the same (tables by their contents; seen keeps
-- a table met again from looping)
local function same(a, b, seen)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	seen = seen or {}
	if seen[a] == b then return true end
	seen[a] = b
	for k, x in pairs(a) do
		if not same(x, b[k], seen) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

-- One GUI slice for the write-back: the keys this call changed (mine
-- against base, the slice as this call read it) laid over the slice the
-- engine holds now (now), so a key another call wrote in between and this
-- one did not touch stays as that call left it. Only the slice's own keys
-- are laid over: when both calls change keys inside the same table under
-- one key, this call's table wins whole (no feature does so today)
local function overlay(base, mine, now)
	-- a slice that is no table (a feature's odd set): as it was set
	if type(mine) ~= "table" or type(now) ~= "table" then return deepcopy(mine) end
	if type(base) ~= "table" then base = {} end
	local out = deepcopy(now)
	for k, x in pairs(mine) do
		if not same(x, base[k]) then out[k] = deepcopy(x) end
	end
	for k in pairs(base) do
		if mine[k] == nil then out[k] = nil end
	end
	return out
end

-- writes the table back when something changed; true when it wrote.
-- The GUI state is read again first and only the slices this call set or
-- made go back, key by key: base's fireReactEvent may run the react
-- handlers at once inside gui.update, and their fireGuiScriptEvent runs a
-- whole guiHandleEvent (its own read and write-back) between this call's
-- read and this flush. Writing this call's whole table back took that
-- call's marks away (a "shown" mark lost: SHOW and "shown" twice, e2e
-- 2026-11-22). The game script's state is written whole as before: its
-- calls do not run inside each other.
function W:flush()
	if not self.dirty or self.broken or self.readOnly then return false end
	self.dirty = false
	local g = self.gui
	if g then
		local ok, d = pcall(function() return self.engine:get() end)
		-- unreadable now: this call's table as before (it was read fine)
		if ok then
			local now = ensure(type(d) == "table" and d or {})
			for id in pairs(g.touched) do
				now.f[id] = overlay(g.base[id], self.data.f[id], now.f[id])
			end
			self.data = now
		end
		-- a further set in this call is laid over what was written now (its
		-- touch takes the slice as written for base), and a further get
		-- hands out the slice as written now (gen: the copies handed out
		-- before go stale)
		g.base, g.touched = {}, {}
		g.gen = g.gen + 1
	end
	local timed = M.timeWrite and not g
	local t0 = timed and perf.now() or nil
	self.engine:set(self.data)
	if timed then M.timeWrite, M.writeUs = nil, t0 and perf.now() - t0 or nil end
	return true
end

-- true when the engine state could not be read in this call (reads it if
-- nothing has yet): get then hands out init data and set is never written
function W:isBroken()
	self:root()
	return self.broken
end

-- Another feature's saved slice as a copy (ctx.peek): changes to it are
-- never saved. nil when that feature has saved nothing, when the state is
-- unreadable, or when the slice is in an older layout than f's
-- stateVersion (f's own game script migrates it on its next get; reading
-- it here would hand out a layout the reader does not expect). Never runs
-- f's init or migrate: a reader must not create another feature's data.
function W:peek(f)
	local root = self:root()
	if self.broken or type(f) ~= "table" then return nil end
	local fs = root.f[f.id]
	if fs == nil or root.v[f.id] ~= ((f.gameScript or {}).stateVersion or 1) then return nil end
	return deepcopy(fs)
end

-- the core's own bookkeeping (on/off transitions, subscriptions)
function W:coreData()
	return self:root().core
end

-- One feature's view: handle:get() / handle:set(slice), the same names as
-- the engine's state. get never returns nil: the first get after a new game,
-- after the feature was added to a running save, or after its stateVersion
-- changed builds the slice with init / migrate.
-- ctx: passed to init and migrate (options, log).
function W:feature(f, ctx)
	local w = self
	local gs = f.gameScript or {}
	local h = {}
	-- the copy handed out in this call: repeated gets see earlier changes
	local copy
	function h:get()
		if copy ~= nil then return copy end
		local root = w:root()
		local fs = root.f[f.id]
		local want = gs.stateVersion or 1
		if w.readOnly then
			-- a slice in an older layout is not this feature's data yet:
			-- the game script migrates it on its next get
			if fs == nil or root.v[f.id] ~= want then return nil end
			copy = deepcopy(fs)
			return copy
		end
		if fs == nil then
			fs = gs.init and gs.init(ctx) or {}
			root.f[f.id], root.v[f.id] = fs, want
			w:markDirty()
		elseif root.v[f.id] ~= want then
			-- no migrate = start over: old data under a new layout is worse
			-- than none
			if gs.migrate then
				fs = gs.migrate(fs, root.v[f.id], ctx)
			else
				fs = gs.init and gs.init(ctx) or {}
			end
			if fs == nil then fs = {} end
			root.f[f.id], root.v[f.id] = fs, want
			w:markDirty()
		end
		copy = deepcopy(fs)
		return copy
	end
	function h:set(fs)
		if w.readOnly then error("game state is read-only in the GUI", 2) end
		if fs == nil then fs = {} end
		local root = w:root()
		-- stored as a copy too: a later change to fs without set stays unsaved
		root.f[f.id] = deepcopy(fs)
		root.v[f.id] = gs.stateVersion or 1
		copy = fs
		w:markDirty()
	end
	-- true when the saved data could not be read in this call: get then
	-- holds init data, and nothing set is written. A feature that sends
	-- something once and records that it did (a notice) checks this first,
	-- or it sends again on every call of a worker that cannot read.
	function h:broken()
		return w:isBroken()
	end
	return h
end

-- GUI state: a slice per feature without versions (the GUI state is not
-- what a save keeps for the game script); get creates an empty slice.
-- Each slice this call makes or sets is noted with the slice as read
-- (gui.base), for flush to write back only what this call changed
function W:guiFeature(f)
	local w = self
	local h = {}
	local copy, copyGen
	-- noted before the first change to the slice in this call
	local function touch(root)
		local g = w.gui
		if not g then
			g = { base = {}, touched = {}, gen = 0 }
			w.gui = g
		end
		if g.touched[f.id] then return end
		g.touched[f.id] = true
		if g.base[f.id] == nil then g.base[f.id] = deepcopy(root.f[f.id]) end
	end
	local function gen() return w.gui and w.gui.gen or 0 end
	function h:get()
		if copy ~= nil and copyGen == gen() then return copy end
		local root = w:root()
		if root.f[f.id] == nil then
			touch(root)
			root.f[f.id] = {}
			w:markDirty()
		end
		copy, copyGen = deepcopy(root.f[f.id]), gen()
		return copy
	end
	function h:set(fs)
		fs = fs == nil and {} or fs
		local root = w:root()
		touch(root)
		root.f[f.id] = deepcopy(fs)
		copy, copyGen = fs, gen()
		w:markDirty()
	end
	return h
end

return M
