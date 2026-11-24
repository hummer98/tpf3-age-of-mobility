-- content/mod.script.lua: version line, stale core, runFn / postRunFn
local T = ...

-- the index read by mod.script swapped for these features
local function withFeatures(files, fn)
	local saved = {}
	local names = {}
	for name, f in pairs(files) do
		local path = T.registry.modulePath(name)
		saved[path] = package.loaded[path]
		package.loaded[path] = f
		names[#names + 1] = name
	end
	table.sort(names)
	local savedIndex = package.loaded[T.registry.INDEX_PATH]
	package.loaded[T.registry.INDEX_PATH] = names
	local ok, err = pcall(fn)
	for path, v in pairs(saved) do package.loaded[path] = v end
	package.loaded[T.registry.INDEX_PATH] = savedIndex
	if not ok then error(err, 0) end
end

T.test("runFn: logs running vN and the switches, installs modifiers", function()
	local w = T.mock.world()
	withFeatures({
		a = { id = "a", name = { ja = "a", en = "a" }, modifiers = { loadModel = function(_, d) d.a = true end } },
		b = { id = "b", name = { ja = "b", en = "b" }, defaultEnabled = false },
	}, function()
		T.modScript().runFn({}, {}, { hummer_age_of_mobility = {} })
	end)
	T.eq(w.logsWith("[AgeOfMobility] running v" .. T.core.VERSION .. " (build " .. T.core.BUILD .. "): a=on b=off"), 1)
	T.eq(w.applyModifiers("loadModel", "m.mdl", {}).a, true)
end)

T.test("runFn: no features still logs the version", function()
	local w = T.mock.world()
	withFeatures({}, function() T.modScript().runFn({}, nil, nil) end)
	T.eq(w.logsWith("[AgeOfMobility] running v" .. T.core.VERSION .. " (build " .. T.core.BUILD .. "): (no features)"), 1)
end)

T.test("runFn: a broken feature is logged and skipped", function()
	local w = T.mock.world()
	withFeatures({ a = { id = "wrong", name = { ja = "a", en = "a" } } }, function()
		T.modScript().runFn({}, {}, {})
	end)
	T.eq(w.logsWith("feature skipped: a: id must equal the file name"), 1)
	T.eq(w.logsWith("running v"), 1)
end)

T.test("runFn / postRunFn: a stale core (older build or missing function) applies nothing", function()
	local w = T.mock.world()
	local ran = false
	withFeatures({ a = { id = "a", name = { ja = "a", en = "a" }, postRunFn = function() ran = true end,
		modifiers = { loadModel = function() end } } }, function()
		local core = T.core
		-- the core (and features, index) a game kept from before an update
		local b = core.BUILD
		core.BUILD = "00000000"
		local ms = T.modScript()
		ms.runFn({}, {}, {})
		ms.postRunFn({}, {}, {})
		core.BUILD = b
		local f = core.installModifiers
		core.installModifiers = nil
		T.modScript().runFn({}, {}, {})
		core.installModifiers = f
	end)
	T.eq(ran, false)
	T.eq(next(w.modifiers), nil)
	T.eq(w.logsWith("core is from before the last update"), 3)
	T.eq(w.logsWith("build 00000000 (want " .. T.core.BUILD .. ")"), 2)
	T.eq(w.logsWith("(installModifiers)"), 1)
	T.eq(w.logsWith("running v"), 0)
end)

T.test("postRunFn: runs enabled features with their options from the third argument", function()
	local w = T.mock.world()
	local got
	withFeatures({ a = { id = "a", name = { ja = "a", en = "a" },
		params = { { key = "k", name = { ja = "k", en = "k" }, values = { { value = "x", ja = "x", en = "x" }, { value = "y", ja = "y", en = "y" } } } },
		postRunFn = function(ctx) got = ctx.options.k end } }, function()
		T.modScript().postRunFn({}, {}, { hummer_age_of_mobility = { a__k = 2 } })
	end)
	T.eq(got, "y")
	T.eq(#w.logs, 0, "quiet when all went well")
end)

T.test("mod.script BUILD matches core.BUILD and is not empty", function()
	local src = assert(io.open(T.root .. "/content/mod.script.lua")):read("*a")
	T.eq(src:match('local BUILD = "([^"]*)"'), T.core.BUILD)
	T.truthy(#T.core.BUILD == 8, "8 hex digits")
end)

T.test("preRunFn: finds the base config and the params in either signature", function()
	local w = T.mock.world()
	local got = {}
	withFeatures({ a = { id = "a", name = { ja = "a", en = "a" },
		params = { { key = "k", name = { ja = "k", en = "k" }, values = { { value = "x", ja = "x", en = "x" }, { value = "y", ja = "y", en = "y" } } } },
		preRunFn = function(ctx, cfg, base) got[#got + 1] = { ctx.options.k, cfg, base } end } }, function()
		local cfg = { costs = {}, treeCostYearMultipliers = {} }
		local all = { [""] = { s = 3 }, hummer_age_of_mobility = { a__k = 2 } }
		-- base: (captureParams, configDict, allModParams, baseConfig)
		T.modScript().preRunFn({}, { { "climate", "x" } }, all, cfg)
		-- Timetables 6037864: (configDict, allModParams, baseConfig)
		T.modScript().preRunFn({ { "climate", "x" } }, all, cfg)
		for _, g in ipairs(got) do
			T.eq(g[1], "y"); T.eq(g[2], cfg); T.eq(g[3].s, 3)
		end
		T.eq(#got, 2)
		-- no base config: logged, nothing run
		T.modScript().preRunFn({}, {}, all, nil)
		T.eq(#got, 2)
	end)
	T.eq(w.logsWith("no base config among the arguments"), 1)
end)

T.test("preRunFn: a stale core applies nothing", function()
	local w = T.mock.world()
	local ran = false
	withFeatures({ a = { id = "a", name = { ja = "a", en = "a" }, preRunFn = function() ran = true end } }, function()
		local b = T.core.BUILD
		T.core.BUILD = "00000000"
		T.modScript().preRunFn({}, {}, { hummer_age_of_mobility = {} }, { costs = {} })
		T.core.BUILD = b
	end)
	T.eq(ran, false)
	T.eq(w.logsWith("Nothing applied at preRunFn"), 1)
end)

T.test("runFn / postRunFn: the config dict and other features' options reach the load-time ctx", function()
	local w = T.mock.world()
	local seen = {}
	withFeatures({
		a = { id = "a", name = { ja = "a", en = "a" },
			params = { { key = "p", name = { ja = "p", en = "p" }, values = { { value = "x", ja = "x", en = "x" }, { value = "y", ja = "y", en = "y" } }, default = 2 } } },
		b = { id = "b", name = { ja = "b", en = "b" },
			modifiers = { loadModel = function(_, d, ctx) seen.model = { dict = ctx.configDict, a = ctx.optionsOf("a"), none = ctx.optionsOf("zz") } return d end },
			postRunFn = function(ctx) seen.post = ctx.configDict end },
	}, function()
		-- base's shape: runFn(captureParams, configDict = { {k, v} }, allModParams)
		local cd = { { "climate", "temperate" }, { "nameList", "::/names/japan/japan.names" } }
		local ms = T.modScript()
		ms.runFn({}, cd, { hummer_age_of_mobility = {} })
		w.applyModifiers("loadModel", "m.mdl", {})
		ms.postRunFn({}, cd, { hummer_age_of_mobility = {} })
	end)
	T.eq(seen.model.dict.nameList, "::/names/japan/japan.names")
	T.eq(seen.model.dict.climate, "temperate")
	T.eq(seen.model.a.p, "y")
	T.eq(seen.model.a.enabled, true)
	T.eq(seen.model.none, nil)
	T.eq(seen.post.nameList, "::/names/japan/japan.names")
	-- a game that hands the dict third: still found
	seen = {}
	withFeatures({
		b = { id = "b", name = { ja = "b", en = "b" },
			modifiers = { loadModel = function(_, d, ctx) seen.dict = ctx.configDict return d end } },
	}, function()
		T.modScript().runFn({}, { hummer_age_of_mobility = {} }, { { "climate", "dry" } })
		w.applyModifiers("loadModel", "m.mdl", {})
	end)
	T.eq(seen.dict and seen.dict.climate, "dry")
end)
