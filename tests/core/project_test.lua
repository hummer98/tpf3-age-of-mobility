-- the project as a whole: index, test files, template, script entry points
local T = ...

T.test("index: every listed feature loads without errors", function()
	local r = T.registry.loadIndex()
	T.eq(#r.errors, 0, table.concat(r.errors, "; "))
end)

T.test("index: every listed feature has tests/features/<name>_test.lua", function()
	local have = {}
	for _, f in ipairs(T.listTests(T.root .. "/tests/features")) do have[f] = true end
	for _, f in ipairs(T.registry.loadIndex().list) do
		T.truthy(have[f.id .. "_test.lua"], "missing tests/features/" .. f.id .. "_test.lua")
	end
end)

T.test("template: valid and runs through every hook", function()
	local f = dofile(T.root .. "/tools/feature_template.lua")
	T.eq(#T.registry.validate(f, "template"), 0, table.concat(T.registry.validate(f, "template"), "; "))
	local w = T.mock.world()
	T.dispatch.installModifiers({ f }, T.options({ f }, {}), addModifier)
	T.eq(w.applyModifiers("loadModel", "x.mdl", { k = 1 }).k, 1)
	T.eq(#select(2, T.dispatch.runPostRun({ f }, T.options({ f }, {}))), 0)
	w.modParams = { template__strength = 2 }
	local s = T.gameScript({ f }, w)
	s.update(nil, w.state, 1)
	T.eq(w.state.data.f.template.count, 0)
	T.eq(s.handleEvent(nil, w.state, "", "TransportVehicleSystem", "OnCalcTicketPrice", {})[0], 2)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(w.logsWith("failed"), 0)
end)

T.test("template test: tools/feature_test_template.lua runs against the template", function()
	local before = 0
	local chunk = assert(loadfile(T.root .. "/tools/feature_test_template.lua"))
	-- the template test loads feature "template": hand it the template file
	local path = T.registry.modulePath("template")
	package.loaded[path] = dofile(T.root .. "/tools/feature_template.lua")
	local inner = setmetatable({ test = function(_, fn) before = before + 1; fn() end }, { __index = T })
	chunk(inner)
	package.loaded[path] = nil
	T.truthy(before > 0)
end)

T.test("age_of_mobility.script: entry points hand over to the features of the index", function()
	local w = T.mock.world()
	local s = T.loadScript()
	s.update(nil, w.state, 1)
	T.eq(s.handleEvent(nil, w.state, "", "x", "NoSuchEvent", nil), nil)
	s.guiUpdate(nil, w.state, w.guiState)
	s.guiUpdate(nil, w.state, w.guiState)
	T.eq(s.guiHandleEvent(nil, w.state, w.guiState, "", "x", "y", nil), nil)
	T.eq(w.logsWith("GUI running v" .. T.core.VERSION), 1, "once per load")
end)

T.test("age_of_mobility.script: unreadable params warned once per worker, then read", function()
	local w = T.mock.world()
	w.paramsFail = true
	local s = T.loadScript()
	s.update(nil, w.state, 1); s.update(nil, w.state, 1)
	T.eq(w.logsWith("mod params unreadable"), 1)
	w.paramsFail = false
	s.update(nil, w.state, 1)
	T.eq(w.logsWith("mod params unreadable"), 1)
end)

T.test("gs.lua names every entry point the script has", function()
	local src = assert(io.open(T.root .. "/content/age_of_mobility.gs.lua")):read("*a")
	local s = T.loadScript()
	local n = 0
	for fn in src:gmatch('age_of_mobility%.script@(%w+)') do
		n = n + 1
		T.eq(type(s[fn]), "function", fn)
	end
	T.eq(n, 4)
end)

T.test("T.worker: feature file read again (module locals fresh), other modules kept unless listed", function()
	local w = T.mock.world()
	local path = T.registry.modulePath("greenify_off")
	local _, fs1 = T.worker("greenify_off", w)
	local first = package.loaded[path]
	local gs, fs2 = T.worker({ "greenify_off" }, w)
	T.truthy(package.loaded[path] ~= first, "a new copy of the feature file")
	T.truthy(fs1[1] ~= fs2[1]); T.eq(fs2[1].id, "greenify_off")
	T.eq(type(gs.update), "function")
	local sub = "hummer_age_of_mobility::/features/greenify_off/match.lua"
	local m = require(sub)
	T.worker("greenify_off", w)
	T.eq(require(sub), m, "submodules stay unless listed")
	T.worker("greenify_off", w, { modules = { sub } })
	T.truthy(require(sub) ~= m, "listed: read again")
end)
