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

-- A GUI event reaches guiHandleEvent only when some game script
-- subscribes its name (gameScript.events; E-20261128-10: the town
-- window's attraction line asked an unlisted name and never got an
-- answer). Every name content sends with api.gui.fireGuiScriptEvent,
-- followed through its constant (a local, M.X, a table field, a module
-- required by path, a function's parameter to its callers), is listed.
T.test("gui events: every name sent with fireGuiScriptEvent is in some feature's gameScript.events", function()
	local function read(path)
		local fh = io.open(path, "rb")
		if not fh then return nil end
		local s = fh:read("*a")
		fh:close()
		return s
	end
	local function esc(s) return (s:gsub("%p", "%%%1")) end
	local subs = {}
	for _, f in ipairs(T.registry.loadIndex().list) do
		for _, e in ipairs(f.gameScript and f.gameScript.events or {}) do subs[e] = true end
	end
	local files = {}
	local p = io.popen('cd "' .. T.root .. '" && grep -rl "fireGuiScriptEvent" content --include=*.lua')
	for line in p:lines() do files[#files + 1] = line end
	p:close()
	T.truthy(#files > 0)
	-- the string a field Y has in src: Y = "..." (M.Y = ..., a table's Y = ...)
	local function field(src, y)
		return src and (src:match("[%s%.{,]" .. esc(y) .. "%s*=%s*\"([^\"]+)\""))
	end
	local function resolve(src, expr, depth, out)
		depth = depth or 0
		out = out or {}
		if depth > 3 then return out end
		expr = expr:gsub("^%s+", ""):gsub("%s+$", "")
		local lit = expr:match('^"([^"]+)"$')
		if lit then out[#out + 1] = lit; return out end
		local x, y = expr:match("^([%w_]+)%.([%w_]+)$")
		if x and src:find("local%s+" .. esc(x) .. "[%w_, ]*=%s*spec%." .. esc(x) .. "[^%w_]") then
			-- a module that comes with M.new's spec: of each file that makes one
			local n, q = 0, io.popen('cd "' .. T.root .. '" && grep -rlE "\\b' .. x .. ' = [a-z]+, name = " content --include=*.lua')
			for path in q:lines() do
				local s = read(T.root .. "/" .. path)
				n = n + 1
				resolve(s, s:match("%f[%w_]" .. esc(x) .. " = (%l+), name = ") .. "." .. y, depth + 1, out)
			end
			q:close()
			T.truthy(n >= 2, "the specs found: " .. n)
			return out
		end
		if x then
			local mod = src:match("local%s+" .. esc(x) .. "%s*=%s*require%s*%(?%s*\"hummer_age_of_mobility::/([^\"]+)\"")
			local v = mod and field(read(T.root .. "/content/" .. mod), y) or field(src, y)
			out[#out + 1] = v or ("?" .. expr)
			return out
		end
		local v = src:match("local%s+" .. esc(expr) .. "%s*=%s*\"([^\"]+)\"")
		if v then out[#out + 1] = v; return out end
		-- a parameter: what the function's callers pass first
		local fn = src:match("local%s+function%s+([%w_]+)%s*%(%s*" .. esc(expr) .. "[%s,%)]")
		if fn then
			local n = 0
			for arg in src:gmatch("[^%w_]" .. esc(fn) .. "%(%s*([^,%)]+)") do
				if arg ~= expr then n = n + 1; resolve(src, arg, depth + 1, out) end
			end
			if n > 0 then return out end
		end
		out[#out + 1] = "?" .. expr
		return out
	end
	local seen = 0
	for _, path in ipairs(files) do
		local src = read(T.root .. "/" .. path)
		-- the calls in code only (a comment may name the function)
		local code = src:gsub("%-%-[^\n]*", "")
		for expr in code:gmatch("fireGuiScriptEvent%s*,%s*[^,]+,%s*([^,%)]+)") do
			for _, name in ipairs(resolve(src, expr)) do
				seen = seen + 1
				T.truthy(name:sub(1, 1) ~= "?", path .. ": the name " .. name .. " not followed to a string")
				T.truthy(subs[name], path .. ": " .. name .. " is sent to the GUI script but no feature's gameScript.events lists it")
			end
		end
	end
	T.truthy(seen >= 20, "the calls found: " .. seen)
end)
