-- The load-time report: mod.script's postRunFn writes core/aom_load_marker.res,
-- the game script and the GUI read it (core/load_marker.lua). Regression of
-- 2026-11-15: a load on a stale core applied nothing while the Sim Pool's
-- "running ... =on" lines looked fine.
local T = ...

local LM = require "hummer_age_of_mobility::/core/load_marker.lua"

-- the marker resource as the game loads it from the file
local function markerRep(w, opts)
	local env = setmetatable({}, { __index = _G })
	local chunk = assert(loadfile(T.root .. "/content/core/aom_load_marker.res.lua", "t", env))
	chunk()
	local d = env.data()
	T.eq(d.type, "game_script_config")
	return w.genericRep({ { LM.RES, d.data } }, opts)
end

local function marker(rep) return rep.data(1) end

-- runs mod.script's postRunFn with no features (the index swapped out)
local function postRun(stale)
	local saved = package.loaded[T.registry.INDEX_PATH]
	package.loaded[T.registry.INDEX_PATH] = {}
	local b = T.core.BUILD
	if stale then T.core.BUILD = "00000000" end
	local ok, err = pcall(function() T.modScript().postRunFn({}, {}, {}) end)
	T.core.BUILD = b
	package.loaded[T.registry.INDEX_PATH] = saved
	if not ok then error(err, 0) end
end

local function notices(w)
	local n = 0
	for _, c in ipairs(w.sent) do
		if c.name == "add" and c.p and c.p.type == LM.NOTICE_TYPE then n = n + 1 end
	end
	return n
end

T.test("marker file: unwritten data reads as unknown", function()
	local w = T.mock.world()
	markerRep(w)
	local m = LM.read()
	T.eq(m.status, "none")
	local kind, text = LM.verdict(m, T.core.BUILD)
	T.eq(kind, "unknown")
	T.truthy(text:find("postRunFn left no record", 1, true), text)
end)

T.test("mod.script and load_marker name the same resource", function()
	local src = assert(io.open(T.root .. "/content/mod.script.lua")):read("*a")
	T.eq(src:match('local MARKER = "([^"]*)"'), LM.RES)
	T.eq(src:match('local MARKER_NEEDLE = "([^"]*)"'), LM.NEEDLE)
	T.truthy(LM.RES:find(LM.NEEDLE, 1, true))
	T.truthy(io.open(T.root .. "/content/core/restart_notice.res.lua"), "notification type file")
end)

T.test("postRunFn on the current core: marker applied, with the build and a stamp per load", function()
	local w = T.mock.world()
	local rep = markerRep(w)
	postRun(false)
	local m = marker(rep)
	T.eq(m.status, "applied")
	T.eq(m.build, T.core.BUILD)
	T.eq(m.failed, 0)
	T.truthy(type(m.stamp) == "string" and #m.stamp > 0)
	local first = m.stamp
	postRun(false)
	T.truthy(marker(rep).stamp ~= first, "a new stamp each load")
	T.eq(LM.verdict(marker(rep), T.core.BUILD), "applied")
end)

T.test("postRunFn on a stale core: marker stale, nothing else applied", function()
	local w = T.mock.world()
	local rep = markerRep(w)
	postRun(true)
	local m = marker(rep)
	T.eq(m.status, "stale")
	T.eq(m.core, "00000000")
	T.eq(m.build, T.core.BUILD)
	local kind, text = LM.verdict(m, T.core.BUILD)
	T.eq(kind, "skipped")
	T.truthy(text:find("SKIPPED (stale core 00000000", 1, true), text)
	T.eq(w.logsWith("Nothing applied at postRunFn"), 1)
end)

T.test("postRunFn: marker found by getName when find misses; not found or no rep is logged, never raises", function()
	local w = T.mock.world()
	local rep = markerRep(w, { noFind = true })
	postRun(false)
	T.eq(marker(rep).status, "applied")
	w = T.mock.world()
	w.genericRep({})
	postRun(false)
	T.eq(w.logsWith("load marker not written (not found)"), 1)
	w = T.mock.world()
	api.res.genericRep = nil
	postRun(false)
	T.eq(w.logsWith("load marker not written"), 0, "no rep (tests, tools): quiet")
end)

T.test("verdict: every case", function()
	T.eq(LM.verdict(nil, "b", "no genericRep here"), "unknown")
	T.truthy(select(2, LM.verdict(nil, "b", "no genericRep here")):find("no genericRep here", 1, true))
	T.eq(LM.verdict({ status = "applied", build = "b" }, "b"), "applied")
	T.truthy(select(2, LM.verdict({ status = "applied", build = "b", failed = 2 }, "b")):find("2 postRunFn failed", 1, true))
	-- the load ran other files than this Lua state: one of them is stale
	T.eq(LM.verdict({ status = "applied", build = "a" }, "b"), "skipped")
	T.eq(LM.verdict({ status = "stale", build = "b", core = "a" }, "b"), "skipped")
	T.eq(LM.verdict({}, "b"), "unknown")
	T.eq(LM.verdict("x", "b"), "unknown")
end)

T.test("game script: one 'game running ... load-time: applied' line per load, whatever the worker", function()
	local w = T.mock.world()
	local rep = markerRep(w)
	postRun(false)
	T.loadScript().update(nil, w.state, 1)
	T.loadScript().update(nil, w.state, 1)
	T.eq(w.logsWith("game running v" .. T.core.VERSION .. " (build " .. T.core.BUILD .. "): load-time: applied at postRunFn; "), 1)
	T.eq(notices(w), 0)
	-- the next load: a new stamp, a new line
	postRun(false)
	T.loadScript().update(nil, w.state, 1)
	T.eq(w.logsWith("load-time: applied"), 2)
	T.truthy(rep)
end)

T.test("game script: a stale load says SKIPPED once per load, sends no notification itself", function()
	local w = T.mock.world()
	markerRep(w)
	postRun(true)
	local s = T.loadScript()
	s.update(nil, w.state, 1)
	T.loadScript().update(nil, w.state, 1)
	-- the same worker at its next bookkeeping
	for _ = 1, T.dispatch.CORE_CHECK_EVERY do s.update(nil, w.state, 1) end
	T.eq(w.logsWith("load-time: SKIPPED (stale core 00000000"), 1)
	T.eq(notices(w), 0, "the GUI sends it")
end)

T.test("game script: an unreadable state logs once per worker", function()
	local w = T.mock.world()
	markerRep(w)
	postRun(true)
	w.state.get = function() error("busy") end
	local s = T.loadScript()
	for _ = 1, T.dispatch.CORE_CHECK_EVERY + 1 do s.update(nil, w.state, 1) end
	T.eq(w.logsWith("load-time: SKIPPED"), 1)
end)

T.test("game script: no marker (no rep, or the resource missing) is unknown, once for the save", function()
	local w = T.mock.world()
	local s = T.loadScript()
	for _ = 1, T.dispatch.CORE_CHECK_EVERY + 1 do s.update(nil, w.state, 1) end
	T.eq(w.logsWith("load-time: unknown (no genericRep here)"), 1)
	w.genericRep({})
	T.loadScript().update(nil, w.state, 1)
	T.eq(w.logsWith("load-time: unknown"), 1, "other workers stay quiet")
end)

T.test("game script and GUI: a load of another build than this Lua state is SKIPPED? with a notification", function()
	local w = T.mock.world()
	local rep = markerRep(w)
	postRun(false)
	-- what a fresh load wrote, read by a state whose core is another one
	rep.data(1).build = "ffffffff"
	T.loadScript().update(nil, w.state, 1)
	T.eq(w.logsWith("load-time: SKIPPED? (the load ran build ffffffff, this Lua state has " .. T.core.BUILD), 1)
	T.loadScript().guiUpdate(nil, w.state, w.guiState)
	T.eq(notices(w), 1)
end)

T.test("game script: a worker that reported reads the marker again only after a while", function()
	local w = T.mock.world()
	local rep = markerRep(w)
	postRun(false)
	local finds = 0
	local find = rep.find
	rep.find = function(n) finds = finds + 1; return find(n) end
	local s = T.loadScript()
	for _ = 1, 3 * T.dispatch.CORE_CHECK_EVERY + 1 do s.update(nil, w.state, 1) end
	T.eq(finds, 1)
end)

T.test("GUI: the GUI running line carries the load-time result, one restart notification per load", function()
	local w = T.mock.world()
	markerRep(w)
	postRun(true)
	local s = T.loadScript()
	s.guiUpdate(nil, w.state, w.guiState)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.logsWith("GUI running v" .. T.core.VERSION .. " (build " .. T.core.BUILD .. "), load-time: SKIPPED"), 1)
	T.eq(notices(w), 1)
	local p
	for _, c in ipairs(w.sent) do if c.p and c.p.type == LM.NOTICE_TYPE then p = c.p.params end end
	T.eq(p.core, "00000000")
	-- the key UI Overhaul's notification ridge groups by (type + param)
	T.eq(p.param, "restart")
	-- the key only groups: the notice reads the same with or without it
	local build = T.mock.useFn("hummer_age_of_mobility::/core/restart_notice.script@build")
	local bare = { load = p.load, core = p.core, here = p.here }
	for _, lang in ipairs({ "ja", "en" }) do
		T.eq(build(p, lang).title, build(bare, lang).title); T.eq(build(p, lang).description, build(bare, lang).description)
	end
	-- an applied load: no notification
	w = T.mock.world()
	markerRep(w)
	postRun(false)
	T.loadScript().guiUpdate(nil, w.state, w.guiState)
	T.eq(notices(w), 0)
	T.eq(w.logsWith("load-time: applied at postRunFn"), 1)
end)

T.test("restart notification: title and text in ja / en, odd params", function()
	local N = T.mock.useFn("hummer_age_of_mobility::/core/restart_notice.script@build")
	local ja = N({ load = "abc", core = "def" }, "ja")
	T.truthy(ja.title:find("再起動", 1, true))
	T.truthy(ja.description:find("abc", 1, true) and ja.description:find("def", 1, true))
	local en = N(nil, "en")
	T.truthy(en.title:find("restart the game", 1, true))
	T.truthy(en.description:find("build ?", 1, true), en.description)
	-- a language without a translation: the English (a made-up empty file,
	-- the real one may have it)
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	package.loaded[l10n.modulePath("fr")] = {}
	l10n.reset()
	local ok, fr = pcall(N, {}, "fr")
	package.loaded[l10n.modulePath("fr")] = nil
	l10n.reset()
	T.truthy(ok and fr, "shown")
	T.eq(fr.title, en.title)
	local use = T.mock.useFn("hummer_age_of_mobility::/core/restart_notice.script@useDataState")
	T.truthy(use({ load = "a" }).title)
end)

T.test("dispatch: a failing core check is logged once per worker and does not stop the features", function()
	local w = T.mock.world()
	local n = 0
	local f = { id = "a", name = { ja = "a", en = "a" }, gameScript = { update = function() n = n + 1 end } }
	local s = T.dispatch.script({ f }, function() return T.options({ f }, {}), true end, function() error("boom") end)
	for _ = 1, T.dispatch.CORE_CHECK_EVERY + 1 do s.update(nil, w.state, 1) end
	T.eq(w.logsWith("core check failed"), 1)
	T.eq(n, T.dispatch.CORE_CHECK_EVERY + 1)
end)
