-- Offline tests for Age of Mobility Rework.
--   luajit tests/run.lua
--   luajit tests/run.lua --release   the same before a release (tools/package.py):
--                                    stops at once in a development build
-- Runs tests/core/*_test.lua, then tests/features/*_test.lua. A test file
-- gets the harness T as its chunk argument (local T = ...) and calls
-- T.test(name, fn); nothing here needs editing when a feature is added.
local root = (arg and arg[0] or "tests/run.lua"):match("^(.*)/tests/[^/]*$") or "."
dofile(root .. "/tools/env.lua")(root)
-- the game's Lua 5.2 lacks some of LuaJIT's functions: removed before any
-- of the mod's code is read (tests/lua52.lua, CONTRIBUTING.md)
local lua52 = dofile(root .. "/tests/lua52.lua")
lua52.apply()
local testEnv = lua52.testEnv()

local failures, passes = 0, 0
local T = { root = root }
local current = ""

function T.test(name, fn)
	local full = current ~= "" and (current .. ": " .. name) or name
	local ok, err = xpcall(fn, debug.traceback)
	if ok then passes = passes + 1; print("PASS " .. full)
	else failures = failures + 1; print("FAIL " .. full .. "\n     " .. tostring(err)) end
end

function T.eq(a, b, msg)
	if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

function T.near(a, b, eps, msg)
	if type(a) ~= "number" or type(b) ~= "number" or math.abs(a - b) > (eps or 1e-9) then
		error((msg or "not near") .. ": " .. tostring(a) .. " vs " .. tostring(b), 2)
	end
end

function T.truthy(v, msg)
	if not v then error((msg or "expected a true value") .. ": " .. tostring(v), 2) end
end

-- the error message of fn, or a failure when fn does not raise
function T.raises(fn, msg)
	local ok, err = pcall(fn)
	if ok then error((msg or "expected an error") .. ", none raised", 2) end
	return tostring(err)
end

-- The shell line that makes a fresh scratch folder and prints its path:
-- under $TMPDIR when it is set, else tests/tmp/ in the checkout (git
-- ignores it), so a run does not fill a small tmpfs /tmp. The path is made
-- absolute (a relative TMPDIR too), since tests hand it to tools run from
-- another folder. Kept apart from T.tempDir so a test can run it with
-- another TMPDIR and cwd.
function T.tempDirShell(prefix)
	if type(prefix) ~= "string" or not prefix:match("^[%w_]+$") then
		error("tempDir: prefix must be letters, digits and _: " .. tostring(prefix), 2)
	end
	return 'd="${TMPDIR:-$(cd "' .. root .. '" && pwd)/tests/tmp}"'
		.. ' && mkdir -p "$d" && d="$(cd "$d" && pwd)" && mktemp -d "$d/' .. prefix .. '.XXXXXX"'
end

-- a fresh scratch folder named prefix.XXXXXX (see T.tempDirShell); the
-- caller removes it, in a pcall so a failed check does not leave it behind
function T.tempDir(prefix)
	local p = io.popen(T.tempDirShell(prefix))
	local dir = p:read("*l")
	p:close()
	if not dir or dir == "" then error("tempDir: mktemp failed", 2) end
	return dir
end

T.lua52 = lua52
T.mock = assert(loadfile(root .. "/tests/mock_api.lua", "t", testEnv))()

-- every module of the mod read again from disk: each test file starts as
-- a new Lua state would, and one file's changes to a module stay there
function T.fresh()
	for name in pairs(package.loaded) do
		if type(name) == "string" and name:find("^hummer_age_of_mobility::/") then package.loaded[name] = nil end
	end
	T.registry = require "hummer_age_of_mobility::/core/registry.lua"
	T.dispatch = require "hummer_age_of_mobility::/core/dispatch.lua"
	T.State = require "hummer_age_of_mobility::/core/state.lua"
	T.engine = require "hummer_age_of_mobility::/core/engine.lua"
	T.core = require "hummer_age_of_mobility::/core/core.lua"
	T.unhidden = {}
	-- the features still being made are tested in either build
	-- (content/core/development.lua); T.released for the other one
	T.registry.DEVELOPMENT = true
end

-- fn() as in a released build
function T.released(fn)
	local R = T.registry
	R.DEVELOPMENT = false
	local ok, err = pcall(fn)
	R.DEVELOPMENT = true
	if not ok then error(err, 0) end
end

-- fn() as in a development build, then as in a released one: what is out
-- is the same in both
function T.eitherBuild(fn)
	fn()
	T.released(fn)
end

-- fn() as in a game in the language code (text.language)
function T.inLanguage(code, fn)
	local saved = _G.app
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = code } end } end }
	local ok, err = pcall(fn)
	_G.app = saved
	if not ok then error(err, 0) end
end

-- a feature file, checked like the game loads it; errors raise
function T.feature(name)
	local r = T.registry.load({ name })
	if #r.errors > 0 then error(table.concat(r.errors, "\n"), 2) end
	if T.unhidden[name] then r.byId[name].hidden = nil end
	return r.byId[name]
end

-- A hidden feature is off whatever the game hands over (registry.options),
-- so a test that runs one as if switched on takes its mark off:
-- T.unhide(id) for the rest of the file (T.fresh puts it back), also on
-- the copies T.worker reads again; T.unhiding(id, fn) only while fn runs
-- (put back on an error too). Only the copies T.feature hands out (and so
-- T.worker's) lose the mark: one required some other way (loadIndex,
-- T.loadScript, T.modScript) keeps it, so check the feature really ran.
function T.unhide(id)
	T.unhidden[id] = true
	local f = package.loaded[T.registry.modulePath(id)]
	if type(f) == "table" then f.hidden = nil end
end

function T.unhiding(id, fn)
	return function(...)
		local path = T.registry.modulePath(id)
		local f = package.loaded[path]
		local old, oldMark = type(f) == "table" and f.hidden, T.unhidden[id]
		T.unhide(id)
		local ok, err = xpcall(fn, debug.traceback, ...)
		T.unhidden[id] = oldMark
		-- the copy loaded before, as it was; a copy read again meanwhile
		-- goes on the next read
		if type(f) == "table" then f.hidden = old or nil end
		if package.loaded[path] ~= f then package.loaded[path] = nil end
		if not ok then error(err, 0) end
	end
end

-- options as the game would hand them: raw = {param key = 1-based index}
function T.options(features, raw)
	return T.registry.options(features, raw)
end

-- the game script for these features only, options from w.modParams
-- (w.paramsFail = true: params unreadable). A new call = a new worker.
function T.gameScript(features, w)
	return T.dispatch.script(features, function()
		local ok, all = pcall(api.engine.config.getModParams)
		if not ok then return T.registry.options(features, {}), false end
		return T.registry.options(features, all.hummer_age_of_mobility), true
	end)
end

-- A new worker: the game script for these features with their feature
-- files read again from disk, so the files' module locals (per-worker
-- caches) start empty as in a new Lua state. names: a feature id or a list
-- of them. opts.modules: further module paths to read again (a test that
-- holds the old module, to patch it, keeps a table the feature no longer
-- uses). Returns the script and the freshly loaded features.
function T.worker(names, w, opts)
	if type(names) == "string" then names = { names } end
	for _, name in ipairs(names) do package.loaded[T.registry.modulePath(name)] = nil end
	for _, path in ipairs(opts and opts.modules or {}) do package.loaded[path] = nil end
	local features = {}
	for i, name in ipairs(names) do features[i] = T.feature(name) end
	return T.gameScript(features, w), features
end

-- content/mod.script.lua as the game runs it; returns its data() table
function T.modScript()
	local chunk = assert(loadfile(root .. "/content/mod.script.lua"))
	chunk()
	return data()
end

-- content/age_of_mobility.script.lua, as a new worker sees it
function T.loadScript()
	local chunk = assert(loadfile(root .. "/content/age_of_mobility.script.lua"))
	chunk()
	local s = data()
	s._resetForTests()
	return s
end

local function list(dir)
	local out = {}
	local p = io.popen('ls -1 "' .. dir .. '" 2>/dev/null')
	if p then
		for line in p:lines() do
			if line:match("_test%.lua$") then out[#out + 1] = line end
		end
		p:close()
	end
	table.sort(out)
	return out
end
T.listTests = list

local function runDir(sub)
	for _, file in ipairs(list(root .. "/tests/" .. sub)) do
		current = sub .. "/" .. file:gsub("_test%.lua$", "")
		T.fresh()
		local chunk, err = loadfile(root .. "/tests/" .. sub .. "/" .. file, "t", testEnv)
		if not chunk then
			T.test("load", function() error(err) end)
		else
			local ok, e = xpcall(chunk, debug.traceback, T)
			if not ok then T.test("top level", function() error(e) end) end
		end
	end
	current = ""
end

if arg and arg[1] == "--release" then
	T.test("release: content/core/development.lua is off", function()
		local v = require "hummer_age_of_mobility::/core/development.lua"
		if v ~= false then error("it returns " .. tostring(v) .. ": what is still being made would run in a player's game. Return false there, then luajit tools/generate.lua (docs/release.md)", 0) end
	end)
	-- (no need to wait for the others)
	if failures > 0 then
		print(string.format("\n%d passed, %d failed", passes, failures))
		os.exit(1)
	end
end

runDir("core")
runDir("features")

print(string.format("\n%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
