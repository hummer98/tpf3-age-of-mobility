-- mod.json / strings.json generated from the features' params
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")
local LANGS = require("hummer_age_of_mobility::/core/l10n.lua").LANGS

local fs = {
	{ id = "price_index", name = { ja = "物価指数", en = "Price index" }, description = { ja = "説明", en = "About" },
		params = { { key = "growth", name = { ja = "伸び", en = "Growth" }, tooltip = { ja = "年率", en = "Per year" },
			values = { { value = 0.01, ja = "1%", en = "1%" }, { value = 0.015, ja = "1.5%", en = "1.5%" } }, default = 2 } } },
	{ id = "express", name = { ja = "速達", en = "Express" }, defaultEnabled = false },
}

T.test("params: a switch per feature, then its settings, keys and defaults", function()
	local p = G.params(fs)
	T.eq(#p, 3)
	T.eq(p[1].key, "price_index"); T.eq(p[1].defaultIndex, 1, "on by default = index 1 (0-based)")
	T.eq(p[2].key, "price_index__growth"); T.eq(p[2].defaultIndex, 1); T.eq(p[2].uiType, "ComboBox")
	T.eq(p[3].key, "express"); T.eq(p[3].defaultIndex, 0)
	T.eq(#G.params({}), 0)
end)

T.test("params: mod.json and strings.json agree on every string key", function()
	local mj, sj = G.modJson(fs), G.stringsJson(fs)
	for _, key in ipairs({ "hummer_age_of_mobility_price_index_name", "hummer_age_of_mobility_price_index_tip", "hummer_age_of_mobility_price_index__growth_name",
		"hummer_age_of_mobility_price_index__growth_tip", "hummer_age_of_mobility_price_index__growth_v1", "hummer_age_of_mobility_price_index__growth_v2", "hummer_age_of_mobility_express_name" }) do
		T.truthy(mj:find('"' .. key .. '"', 1, true), "mod.json " .. key)
		local _, n = sj:gsub('"' .. key .. '":', "")
		T.eq(n, #LANGS, "strings.json: every language's block " .. key)
	end
	T.eq(mj:find("hummer_age_of_mobility_express_tip", 1, true), nil, "no tooltip key without a description")
	T.truthy(sj:find('"hummer_age_of_mobility_price_index__growth_v2": "1.5%"', 1, true))
	T.truthy(sj:find('"hummer_age_of_mobility_price_index_name": "物価指数"', 1, true))
	T.truthy(mj:find('"values": ["hummer_age_of_mobility_off", "hummer_age_of_mobility_on"]', 1, true))
	T.truthy(mj:find('"postRunScript": { "fileName": "hummer_age_of_mobility::/mod.script@postRunFn" }', 1, true))
end)

T.test("params: options read back what the generated defaults say", function()
	local o = T.options(fs, { price_index = G.params(fs)[1].defaultIndex + 1, price_index__growth = G.params(fs)[2].defaultIndex + 1 })
	local d = T.options(fs, {})
	T.eq(o.price_index.enabled, d.price_index.enabled)
	T.eq(o.price_index.growth, d.price_index.growth)
	T.eq(d.express.enabled, false)
end)

T.test("json: strings escaped", function()
	T.eq(G.str('a"b\\c\nd'), '"a\\"b\\\\c\\nd"')
	T.eq(G.str("\1"), '"\\u0001"')
end)

T.test("generated files are up to date (else: luajit tools/generate.lua)", function()
	local r = T.registry.loadIndex()
	T.eq(#r.errors, 0, table.concat(r.errors, "; "))
	T.eq(G.readFile(T.root .. "/mod.json"), G.modJson(r.list), "mod.json")
	-- (the texts of a feature still being made go by the build: the file's)
	local strings
	local function made() strings = G.stringsJson(r.list) end
	if require "hummer_age_of_mobility::/core/development.lua" then made() else T.released(made) end
	T.eq(G.readFile(T.root .. "/strings.json"), strings, "strings.json")
	local id = G.buildId(T.root)
	T.eq(G.readFile(T.root .. "/content/core/build.lua"), G.buildLua(id), "content/core/build.lua")
	local ms = G.readFile(T.root .. "/content/mod.script.lua")
	T.eq(G.modScript(ms, id), ms, "BUILD line of content/mod.script.lua")
end)

T.test("build id: changes with any content file, not with the files holding it", function()
	T.eq(G.hash({ "a", "b" }), G.hash({ "a", "b" }))
	T.truthy(G.hash({ "a", "b" }) ~= G.hash({ "a", "c" }))
	T.truthy(G.hash({ "ab", "" }) ~= G.hash({ "a", "b" }), "file boundaries count")
	T.truthy(G.hash({}) ~= G.hash({ "" }))
	T.truthy(G.BUILD_FILES_EXCLUDED["content/mod.script.lua"] and G.BUILD_FILES_EXCLUDED["content/core/build.lua"])
	T.eq(G.modScript('x\nlocal BUILD = "old"\ny', "abc"), 'x\nlocal BUILD = "abc"\ny')
	T.raises(function() G.modScript("no line", "abc") end)
end)

T.test("generated json parses (python3 json, when available)", function()
	local py = io.popen("command -v python3 2>/dev/null"):read("*l")
	if not py or py == "" then return end
	-- not os.tmpname: that is always /tmp (T.tempDir); the folder goes even on an error
	local dir = T.tempDir("aom_params_test")
	local ok, err = pcall(function()
		for i, text in ipairs({ G.modJson(fs), G.stringsJson(fs), G.modJson({}) }) do
			local tmp = dir .. "/" .. i .. ".json"
			local f = assert(io.open(tmp, "wb")); f:write(text); f:close()
			local rc = os.execute(py .. ' -I -c "import json,sys; json.load(open(sys.argv[1], encoding=\'utf-8\'))" "' .. tmp .. '"')
			T.truthy(rc == 0 or rc == true, "json.load failed")
		end
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(err, 0) end
end)

T.test("strings: F.strings go to strings.json in every language, sorted, apart from param keys", function()
	local withStrings = {
		{ id = "notes", name = { ja = "注記", en = "Notes" },
			strings = { title = { ja = "題", en = "Title" }, body = { ja = "本文 {1}", en = "Body \"{1}\"" } } },
		{ id = "plain", name = { ja = "素", en = "Plain" } },
	}
	local sj = G.stringsJson(withStrings)
	local kb, kt = T.registry.stringKey("notes", "body"), T.registry.stringKey("notes", "title")
	T.eq(kt, G.STRING_PREFIX .. "notes__s__title")
	for _, k in ipairs({ kb, kt }) do
		local _, n = sj:gsub('"' .. k .. '":', "")
		T.eq(n, #LANGS, "every language's block " .. k)
	end
	T.truthy(sj:find('"' .. kt .. '": "題"', 1, true))
	T.truthy(sj:find('"' .. kb .. '": "Body \\"{1}\\""', 1, true), "escaped")
	T.truthy(sj:find(kb, 1, true) < sj:find(kt, 1, true), "sorted by key")
	-- not in mod.json: only settings go there
	T.eq(G.modJson(withStrings):find("__s__", 1, true), nil)
	local list = G.strings(withStrings)
	T.eq(#list, 2); T.eq(list[1].key, kb)
	T.eq(#G.strings({}), 0)
end)
