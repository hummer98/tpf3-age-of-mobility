-- The development build (content/core/development.lua): what is still being
-- made runs in it whatever the settings, and in a released one not at all.
local T = ...
local R = T.registry
local G = dofile(T.root .. "/tools/generate.lua")

local function feature(extra)
	local f = { id = "h", name = { ja = "h", en = "h" }, defaultEnabled = false, hidden = true, developing = true }
	for k, v in pairs(extra or {}) do f[k] = v end
	return f
end

local SETTINGS = { {}, { h = 1 }, { h = 2 }, { h = "2" }, { dev_tests = 1 }, { dev_tests = 2 }, { h = 2, dev_tests = 2 }, { dev_tests = "x" } }

T.test("a feature being made: on in a development build, off in a released one, whatever the settings", function()
	local f = feature()
	T.eq(#R.validate(f, "h"), 0)
	for _, raw in ipairs(SETTINGS) do T.eq(R.options({ f }, raw).h.enabled, true) end
	T.eq(R.withheld(f), false)
	T.released(function()
		for _, raw in ipairs(SETTINGS) do T.eq(R.options({ f }, raw).h.enabled, false) end
		T.eq(R.withheld(f), true)
	end)
end)

T.test("one hidden for good is off in both, one that is out goes by its setting in both", function()
	local hidden, out = feature(), feature()
	hidden.developing, out.developing, out.hidden = nil, nil, nil
	local function check()
		T.eq(R.options({ hidden }, { h = 2, dev_tests = 2 }).h.enabled, false); T.eq(R.withheld(hidden), true)
		T.eq(R.options({ out }, { h = 2 }).h.enabled, true); T.eq(R.options({ out }, { dev_tests = 2 }).h.enabled, false); T.eq(R.withheld(out), false)
	end
	check()
	T.released(check)
end)

T.test("only the very value true is a development build", function()
	local saved = R.DEVELOPMENT
	for _, v in ipairs({ "false", 1, {} }) do
		R.DEVELOPMENT = v
		local on = R.options({ feature() }, {}).h.enabled
		R.DEVELOPMENT = saved
		T.eq(on, false, tostring(v))
	end
end)

T.test("the registry takes the one value there is", function()
	local value = require "hummer_age_of_mobility::/core/development.lua"
	T.eq(type(value), "boolean")
	local path = "hummer_age_of_mobility::/core/registry.lua"
	local saved = package.loaded[path]
	package.loaded[path] = nil
	local ok, fresh = pcall(require, path)
	package.loaded[path] = saved
	T.truthy(ok, tostring(fresh))
	T.eq(fresh.DEVELOPMENT, value)
end)

-- what a text for players tells of the feature f: its id, its name or the
-- names it puts in the game, in either case, also over a line's end (an
-- "\n" written out in a JSON file too)
local function told(f, shown)
	shown = shown:lower():gsub("\\n", " "):gsub("%s+", " ")
	local joined = shown:gsub(" ", "")
	local words = { f.id, f.name.en, f.name.ja }
	for _, texts in ipairs({ f.strings or {}, f.runtimeStrings or {} }) do
		for key, t in pairs(texts) do
			if key:find("_name$") then words[#words + 1], words[#words + 2] = t.en, t.ja end
		end
	end
	for _, w in ipairs(words) do
		-- Japanese is broken anywhere, with no space there before
		local ja = w:find("[\128-\255]") ~= nil
		if (ja and joined or shown):find(ja and w:lower():gsub("%s", "") or w:lower(), 1, true) then return w end
	end
	return nil
end

-- what a generated file holds of f: its setting or a text's key. Not by the
-- name: the history texts in there may well say "oil crisis"
local function keyed(f, shown)
	for token in shown:gmatch('"([%w_]+)"') do
		local key = token
		if key:sub(1, #R.STRING_PREFIX) == R.STRING_PREFIX then key = key:sub(#R.STRING_PREFIX + 1) end
		if key:sub(1, #f.id) == f.id then
			local rest = key:sub(#f.id + 1)
			if rest == "" or rest == "_name" or rest == "_tip" or rest:sub(1, 2) == "__" then return token end
		end
	end
	return nil
end

-- the generated files as a released build has them: a development build's
-- strings.json has the texts of what is being made, for the game to read
-- (that the file on disk is what is generated: params_test.lua)
-- more: a made-up feature after the index's
local function released(name, more)
	local s
	T.released(function()
		local list = R.loadIndex().list
		list[#list + 1] = more
		s = name == "mod.json" and G.modJson(list) or G.stringsJson(list)
	end)
	return s
end

-- every place a player reads, and what of f is there; read(name) -> text
local GENERATED = { "mod.json", "strings.json" }
local WRITTEN = { "_metadata/modinfo.json", "CHANGELOG.md", "README.md", "README.ja.md", "docs/modio_description.md" }
local function places(f, read)
	local out = {}
	local function look(names, find)
		for _, name in ipairs(names) do
			local w = find(f, read(name))
			if w then out[#out + 1] = name .. " tells of " .. f.id .. ", still being made: " .. w end
		end
	end
	look(GENERATED, keyed)
	look(WRITTEN, told)
	return table.concat(out, "; ")
end

T.test("nothing of a feature being made is in the settings, the mod's texts or what is written for players", function()
	local function read(name)
		if name == "mod.json" or name == "strings.json" then return released(name) end
		local f = assert(io.open(T.root .. "/" .. name))
		local s = f:read("*a")
		f:close()
		return s
	end
	for _, f in ipairs(R.loadIndex().list) do
		if f.developing then T.eq(places(f, read), "") end
	end
	-- there may be none in the index: one made up among the real ones
	local made = feature({ id = "made_up", name = { ja = "作り物の機能", en = "Made-up feature" }, description = { ja = "作り物", en = "Made up" }, strings = { place_name = { ja = "作り物の展示", en = "Made-up display" } } })
	T.eq(places(made, function(name) return (name == "mod.json" or name == "strings.json") and released(name, made) or read(name) end), "")
	made.hidden, made.developing = nil, nil
	for _, name in ipairs(GENERATED) do T.truthy(keyed(made, released(name, made)), name .. ": there once it is out") end
	local f = feature({ id = "old_train", name = { ja = "古い列車", en = "Old train" }, runtimeStrings = { place_name = { ja = "展示", en = "Train display" }, tip = { ja = "x", en = "x" } } })
	T.eq(told(f, "- x: a train"), nil)
	for _, line in ipairs({ "- `old_train`", "- An old train is kept", "| 古い列車 |", "- a train display", "展示", "- OLD TRAIN", "- Old_Train", "- kept, an old\n  train is", "古い\n列車", "| 古い 列車 |", [["an old\ntrain"]] }) do T.truthy(told(f, line), line) end
	local g = feature({ id = "old_train", name = { ja = "古い列車", en = "Old train" }, strings = { place_name = { ja = "展示", en = "Train display" } } })
	T.truthy(told(g, "- a train display"), "a name of the game's catalogue"); T.truthy(told(g, "展示"))
	-- the two generated files by their keys, as the generator writes them
	for _, key in ipairs({ R.paramKey("old_train"), R.paramKey("old_train", "years"), R.STRING_PREFIX .. "old_train_name", R.STRING_PREFIX .. "old_train_tip", R.stringKey("old_train", "x") }) do
		for _, name in ipairs(GENERATED) do
			T.eq(places(f, function(n) return n == name and '{ "' .. key .. '": 1 }' or "" end), name .. " tells of old_train, still being made: " .. key)
		end
	end
	T.eq(keyed(f, '{ "x": "An old train, 古い列車, old_train", "very_old_train": 1, "old_trains": 1 }'), nil)
	-- (one that is out is found in both: the keys are still made so)
	local out = R.loadIndex().byId.price_index
	for _, name in ipairs(GENERATED) do T.truthy(keyed(out, read(name)), name) end
	-- names the history texts have
	T.truthy(read("strings.json"):lower():find("oil crisis", 1, true), "or this shows nothing")
	for _, x in ipairs({ { "oil_crisis", "石油危機", "Oil crisis" }, { "great_depression", "世界恐慌", "Great Depression" } }) do
		T.eq(places(feature({ id = x[1], name = { ja = x[2], en = x[3] } }), read), "")
	end
	for _, name in ipairs(WRITTEN) do
		T.eq(places(f, function(n) return n == name and "an old train" or "" end), name .. " tells of old_train, still being made: Old train")
	end
end)

T.test("strings.json: the texts of a feature being made in a development build only, of one hidden for good in none", function()
	local texts = { place_name = { ja = "展示", en = "Train display" } }
	local key = '"' .. R.stringKey("h", "place_name") .. '"'
	local function has(f) return select(2, G.stringsJson({ f }, {}):gsub(key, "")) end
	local made, hidden, out = feature({ strings = texts }), feature({ strings = texts }), feature({ strings = texts })
	hidden.developing, out.developing, out.hidden = nil, nil, nil
	for _, f in ipairs({ made, hidden, out }) do f.description = { ja = "h", en = "h" } end
	T.eq(has(made), 13); T.eq(has(hidden), 0); T.eq(has(out), 13)
	T.released(function() T.eq(has(made), 0); T.eq(has(hidden), 0); T.eq(has(out), 13) end)
end)

-- its setting is not offered, but the setting's texts are held to the rules
-- (translated, a tooltip's lines on the screen) before the day it is
T.test("a setting still being made: its name and tooltip in a development build's strings.json, the lines broken, in mod.json in neither", function()
	local wide = string.rep("word ", 60) .. "end"
	local f = feature({ defaultEnabled = true, description = { ja = wide, en = wide },
		params = { { key = "p", name = { ja = "p", en = "p" }, tooltip = { ja = wide, en = wide }, values = { { value = 1, ja = "1", en = "1" } } } } })
	T.eq(#R.validate(f, "h"), 0)
	local function look(n)
		local sj = G.stringsJson({ f }, {})
		for _, key in ipairs({ "h_name", "h_tip", "h__p_name", "h__p_tip", "h__p_v1" }) do
			T.eq(select(2, sj:gsub('"' .. R.STRING_PREFIX .. key .. '"', "")), n, key)
		end
		for tip in sj:gmatch('"' .. R.STRING_PREFIX .. 'h[_p]*_tip": "([^"]*)"') do T.truthy(tip:find("\\n", 1, true), tip) end
		T.eq(keyed(f, G.modJson({ f })), nil)
		T.eq(#G.params({ f }), 0)
		-- asked of the translators in either: their files are the same in both
		T.truthy(G.checkLocales({ f }, {})[R.STRING_PREFIX .. "h_tip"])
	end
	look(13)
	T.released(function() look(0) end)
	-- among what the tooltips' tests go through (settings_tips_test.lua,
	-- tip_wrap_test.lua)
	local texts = G.params({ f }, true)
	T.eq(#texts, 2); T.eq(texts[1].key, "h"); T.eq(texts[1].tooltip, f.description)
	-- hidden for good: nowhere
	f.developing, f.defaultEnabled = nil, false
	T.eq(keyed(f, G.stringsJson({ f }, {})), nil)
	T.eq(G.checkLocales({ f }, {})[R.STRING_PREFIX .. "h_tip"], nil)
	T.eq(#G.params({ f }, true), 0)
end)

-- the core and the harness alone, with no test files: the run itself is
-- what is looked at
T.test("tests/run.lua --release: stops while the value is on, goes on once it is off; without it either passes", function()
	local dir = T.tempDir("aom_development_test")
	local ok, err = pcall(function()
		local function sh(cmd)
			local p = io.popen("( " .. cmd .. " ) 2>&1; echo \"exit $?\"")
			local out = p:read("*a")
			p:close()
			return out
		end
		sh(string.format("cd '%s' && mkdir -p '%s/content' '%s/tests' '%s/tools' && cp -r content/core '%s/content/' && cp tests/run.lua tests/lua52.lua tests/mock_api.lua '%s/tests/' && cp tools/env.lua '%s/tools/'",
			T.root, dir, dir, dir, dir, dir, dir))
		for _, value in ipairs({ true, false }) do
			local f = assert(io.open(dir .. "/content/core/development.lua", "w"))
			f:write("return " .. tostring(value) .. "\n")
			f:close()
			local plain = sh("luajit '" .. dir .. "/tests/run.lua'")
			T.truthy(plain:find("exit 0", 1, true), plain)
			local release = sh("luajit '" .. dir .. "/tests/run.lua' --release")
			T.truthy(release:find(value and "exit 1" or "exit 0", 1, true), release)
			T.eq(release:find("development.lua is off", 1, true) ~= nil, true, release)
			T.eq(release:find("Return false there", 1, true) ~= nil, value, release)
		end
	end)
	os.execute("rm -rf '" .. dir .. "'")
	if not ok then error(err, 0) end
end)
