-- A guard around the mod's entity window plugins (react-plugin recipes in
-- base's industry, town, vehicle and line windows).
--
-- Why: a Lua error in a plugin's render (or in its onMount / onEvent /
-- click) fails base's ReactFramework::Step(), and the GUI reloads with
-- "error ... caused by Age of Mobility Rework" while the window never
-- opens (2026-11-16, industry and town windows, seen in the game). The game writes
-- the error text only into a crash dump, and not every time, so stdout.txt
-- had no message at all. With the guard a failing card is left out (the
-- rest of the window stays) and the error goes to the log once, with the
-- plugin's name and the window's entity.
--
-- The render is still called every time after a failure: react expects the
-- same hooks in the same order on every render, and a render that fails at
-- the same place declares the same hooks again.
--
-- Limits: only the Lua inside the guarded functions is covered. Errors of
-- base's C++ assembly after the render returned are not: e.g. "Recipe
-- child must be a layout" (react_transform.cpp TransformDefault), which a
-- plugin whose root was a Component instead of a layout raised (the actual
-- cause of the 2026-11-16 industry and town window reloads). Child recipes
-- (ContentCard, InfoCalloutWrapper) render outside the guard too, and so
-- does the loading of a plugin script (useFn -> require / data()).
-- A card built from deferred widgets (M.builder below) that fails while
-- its nodes are made (base's makeUserdata: a key the widget does not have)
-- still leaves the nodes made before outside the tree; a failure in the
-- card's own Lua leaves none.
-- When even the fallback raises, the guard returns nil (react.lua: no
-- children); whether TransformDefault takes that as a root is unverified,
-- so every guarded recipe passes a layout fallback.
-- Such an error's full text: the GUI reloads by itself after a failure;
-- make it fail 4 times within 5 s (open the window again and again) so it
-- stops reloading and shows the red screen, and stdout.txt then gets the
-- details (Exception type, Error message, recipe, the transform path).

local perf = require "hummer_age_of_mobility::/core/perf.lua"

local M = {}

M.PREFIX = "[AgeOfMobility] "
-- how often each plugin and stage failed, and the errors already logged
-- (a card renders on every step and every tick: a repeat is not logged)
local counts = {}
local distinct = {}
-- t[i] .. t[j], nils included. Not table.unpack: the game's base/init.lua
-- replaces it with one that takes the table alone (i and j are dropped)
-- and stops at #t, so a click's (nil, "x") would lose the "x"
local function unpackN(t, i, j)
	if i > j then return end
	return t[i], unpackN(t, i + 1, j)
end

local function out(line)
	local f = log and log.message or print
	pcall(f, line)
end

-- the plugin's params: the first plugin of a window may get react's ref
-- info before them (gui_react_util usePlugins' firstRef). Base's react
-- strips it, the tests' mocks do not; either way the params come out.
function M.unwrap(a, b)
	if type(a) == "table" and a.is_react_ref_info then return b end
	return a
end

local function entityOf(params)
	if type(params) ~= "table" then return "?" end
	return tostring(params.entityId)
end

-- the error with its first frames (Lua 5.2 has debug.traceback)
local function trace(err)
	local s = tostring(err)
	if debug and debug.traceback then
		local tb = debug.traceback("", 2) or ""
		local lines = {}
		for l in tb:gmatch("[^\n]+") do
			l = l:gsub("^%s+", "")
			if l ~= "" and l ~= "stack traceback:" then lines[#lines + 1] = l end
			if #lines >= 4 then break end
		end
		if #lines > 0 then s = s .. " | " .. table.concat(lines, " < ") end
	end
	return s
end

-- one log line per plugin, stage and error (the first 80 characters of
-- it), at most M.DISTINCT different errors per plugin and stage: a passing
-- failure logged first must not hide the one that matters. Returns true
-- when it logged.
M.DISTINCT = 3
M.MAX_TEXT = 600

-- base's errors (react.lua makeUserdata) carry a traceback and userdata
-- dumps over many lines: one line, cut
local function oneLine(err)
	local s = tostring(err):gsub("%s*\n%s*", " / ")
	if #s > M.MAX_TEXT then s = s:sub(1, M.MAX_TEXT) .. "..." end
	return s
end

function M.report(name, window, entity, stage, err)
	local key = tostring(name) .. "/" .. tostring(stage)
	counts[key] = (counts[key] or 0) + 1
	local text = oneLine(err)
	local seen = distinct[key] or {}
	distinct[key] = seen
	local sig = text:sub(1, 80)
	if seen[sig] or (seen.n or 0) >= M.DISTINCT then return false end
	seen[sig] = true
	seen.n = (seen.n or 0) + 1
	out(M.PREFIX .. "plugin " .. tostring(name) .. " (" .. tostring(window) .. " window, entity " .. tostring(entity) ..
		") " .. tostring(stage) .. " failed, card left out: " .. text)
	return true
end

-- how often a plugin and stage failed (for the tests)
function M.count(name, stage)
	return counts[tostring(name) .. "/" .. tostring(stage)] or 0
end

function M.reset()
	counts, distinct = {}, {}
end

-- Deferred widgets: a plugin builds its card from these, and its nodes are
-- made only after the whole render succeeded (M.render).
--
-- Why: each builtin or recipe call makes a node in base's react at once
-- (react.lua makeNodeWithProps) and returns its id. A render that fails
-- half way leaves the nodes made so far outside the tree, and base warns
-- "Preserved props id ... - this usually means a recipe was called but not
-- attached to the tree" for each of them; a card that fails on every render
-- did so as long as its window was open (2026-11-16, over 100,000 lines for
-- AoM_IndustryUpgradesCard). base has no call to drop a node. A
-- deferred widget is a plain Lua table until then, so a failed render's
-- half-built card is just dropped.
-- Like a node id in the game, a deferred widget's fields cannot be read
-- back: reading one raises (the card must keep its own lists).
local Deferred = {}
Deferred.__index = function(_, k)
	error("a widget's fields cannot be read back (field " .. tostring(k) .. "): keep the parts in a list of your own", 2)
end

local function isDeferred(v)
	return type(v) == "table" and getmetatable(v) == Deferred
end
M.isDeferred = isDeferred

-- fn (a builtin widget or one of base's recipes, e.g. ContentCard) called
-- later, by M.build; anything else as it is
function M.defer(fn)
	if type(fn) ~= "function" then return fn end
	return function(...)
		return setmetatable({ fn = fn, n = select("#", ...), args = { ... } }, Deferred)
	end
end

-- builtin with every widget deferred; its other fields (type) as they are
function M.builder(b)
	local made = {}
	return setmetatable({}, { __index = function(_, k)
		local v = b[k]
		if type(v) ~= "function" then return v end
		local d = made[k]
		if d == nil then
			d = M.defer(v)
			made[k] = d
		end
		return d
	end })
end

-- a module of base's recipes (content_card, gui_react_util ...) with the
-- named ones deferred; nil stays nil (a base without the module)
function M.deferFields(m, names)
	if type(m) ~= "table" then return m end
	local out = {}
	for k, v in pairs(m) do out[k] = v end
	for _, k in ipairs(names) do out[k] = M.defer(m[k]) end
	return out
end

local build

-- a widget's parameter: a deferred widget, or a list of them (children,
-- rows, cells, extraChildrenPermanent) made; any other value as it is.
-- Only one list deep, and only plain tables: gameCtx and the like pass
-- untouched (the same table, not a copy)
local function buildValue(v)
	if isDeferred(v) then return build(v) end
	if type(v) ~= "table" or getmetatable(v) ~= nil or v[1] == nil then return v end
	local out
	for i = 1, #v do
		if isDeferred(v[i]) then
			if not out then
				out = {}
				for j = 1, #v do out[j] = v[j] end
			end
			out[i] = build(v[i])
		end
	end
	return out or v
end

-- a widget's argument (its parameter table): a copy with the widgets in it
-- made, or the table itself when it holds none
local function buildArg(a)
	if isDeferred(a) then return build(a) end
	if type(a) ~= "table" or getmetatable(a) ~= nil then return a end
	local out
	for k, v in pairs(a) do
		local r = buildValue(v)
		if r ~= v then
			if not out then
				out = {}
				for k2, v2 in pairs(a) do out[k2] = v2 end
			end
			out[k] = r
		end
	end
	return out or a
end

-- the nodes of a deferred tree, made children first (as the plain calls
-- would make them); anything not deferred as it is
build = function(v)
	if not isDeferred(v) then return v end
	local args = {}
	for i = 1, v.n do args[i] = buildArg(v.args[i]) end
	return v.fn(unpackN(args, 1, v.n))
end
M.build = build

-- the plugin's recipe body made safe: fn(params) runs in xpcall; on
-- an error it is reported and fallback() (an empty layout) is returned,
-- or nil (no children) when even that fails. A deferred result (M.builder)
-- is made into nodes only when fn succeeded; that step is guarded too.
function M.render(name, window, fn, fallback)
	return function(a, b)
		local params = M.unwrap(a, b)
		-- timed under the plugin's name (core/perf.lua; the GUI's months)
		local t0 = perf.start()
		local ok, res = xpcall(function() return build(fn(params)) end, trace)
		perf.stop(name, "render", t0)
		if ok then return res end
		M.report(name, window, entityOf(params), "render", res)
		if fallback then
			local okF, node = pcall(function() return build(fallback()) end)
			if okF then return node end
		end
		return nil
	end
end

-- a callback of the plugin (onMount, onEvent, a click) made safe: an error
-- is reported once and swallowed, the window stays
function M.callback(name, window, entity, stage, fn)
	if type(fn) ~= "function" then return fn end
	local kind = "cb." .. tostring(stage)
	return function(...)
		local packed = { n = select("#", ...), ... }
		local t0 = perf.start()
		local ok, res = xpcall(function() return fn(unpackN(packed, 1, packed.n)) end, trace)
		perf.stop(name, kind, t0)
		if ok then return res end
		M.report(name, window, entity, stage, res)
		return nil
	end
end

return M
