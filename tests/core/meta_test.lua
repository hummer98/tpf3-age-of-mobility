-- the mod as a whole in the game's mod list and on mod.io: modinfo.json,
-- mod_name / mod_desc, docs/modio_description.md, the cover image
local T = ...
local G = dofile(T.root .. "/tools/generate.lua")

-- characters, not bytes (mod.io counts characters)
local function chars(s)
	local _, n = s:gsub("[^\128-\191]", "")
	return n
end

local function index()
	local r = T.registry.loadIndex()
	T.eq(#r.errors, 0, table.concat(r.errors, "; "))
	return r.list
end

-- the text of one "## <lang>" section of the docs page
local function section(text, lang)
	local s = text:match("\n## " .. lang .. "\n(.-)\n## ") or text:match("\n## " .. lang .. "\n(.*)$")
	T.truthy(s, "docs section " .. lang)
	return s
end

-- parses with python3's json when python3 is there; returns the decoded
-- key list (sorted, one per line) or nil without python3
local function jsonKeys(text)
	local py = io.popen("command -v python3 2>/dev/null"):read("*l")
	if not py or py == "" then return nil end
	-- not os.tmpname: that is always /tmp (T.tempDir); the folder goes even on an error
	local dir = T.tempDir("aom_meta_test")
	local ok, out = pcall(function()
		local tmp = dir .. "/modinfo.json"
		local f = assert(io.open(tmp, "wb")); f:write(text); f:close()
		local p = io.popen(py .. ' -I -c "import json,sys; print(\\",\\".join(sorted(json.load(open(sys.argv[1], encoding=\'utf-8\')))))" "' .. tmp .. '" 2>&1')
		local s = p:read("*a")
		p:close()
		return s
	end)
	os.execute('rm -rf "' .. dir .. '"')
	if not ok then error(out, 0) end
	return (out:gsub("%s+$", ""))
end

T.test("modinfo.json is up to date (else: luajit tools/generate.lua)", function()
	T.eq(G.readFile(T.root .. "/_metadata/modinfo.json"), G.modinfoJson(index()), "_metadata/modinfo.json")
end)

T.test("modinfo.json: the game's key set, parses as JSON", function()
	local keys = jsonKeys(G.modinfoJson(index()))
	if keys then T.eq(keys, "authors,description,name,summary,tags,url") end
	-- also without features (a fresh index)
	local empty = jsonKeys(G.modinfoJson({}))
	if empty then T.eq(empty, "authors,description,name,summary,tags,url") end
end)

T.test("modinfo.json: name English only, summary in both languages, description one section per language", function()
	local text = G.modinfoJson(index())
	T.truthy(text:find('\n    "name": "Age of Mobility Rework",\n', 1, true), "name")
	T.truthy(text:find(G.str(G.META.en.summary .. " / " .. G.META.ja.summary), 1, true), "summary")
	local desc = "[English] " .. G.META.en.title .. "\n" .. G.description(index(), "en")
		.. "\n\n[日本語] " .. G.META.ja.title .. "\n" .. G.description(index(), "ja")
	local paragraphs = {}
	for p in (desc .. "\n\n"):gmatch("(.-)\n\n") do paragraphs[#paragraphs + 1] = p end
	T.eq(#paragraphs, 2, "no blank line inside a language section")
	T.truthy(paragraphs[1]:find("^%[English%] "), "English first")
	T.truthy(paragraphs[2]:find("^%[日本語%] "), "Japanese second")
	T.truthy(text:find(G.str(desc), 1, true), "description as built")
end)

-- the development settings, dev_tests (the test tools) and perf_meter (the
-- processing time meter, D-20261119-19), are the features off by default:
-- the description names them in the notes, not in the list
local OFF_BY_DEFAULT = { dev_tests = true, perf_meter = true }

T.test("headings say on by default but for the development settings: every feature of the index is, but those", function()
	for _, f in ipairs(index()) do
		-- a hidden feature is off too, but not offered at all (below)
		if not f.hidden then
			T.eq(f.defaultEnabled == false, OFF_BY_DEFAULT[f.id] == true, f.id .. " default: change featuresHeading in tools/generate.lua")
		end
	end
end)

-- transit_subsidy is off and hidden (D-20261126-21): no setting in mod.json,
-- and the description neither lists it nor names it among the development
-- settings
T.test("hidden: transit_subsidy is off, has no param, and the description says nothing of it", function()
	local ts
	for _, f in ipairs(index()) do if f.id == "transit_subsidy" then ts = f end end
	T.truthy(ts, "still in the index: the code stays")
	T.eq(ts.hidden, true); T.eq(ts.defaultEnabled, false)
	for _, p in ipairs(G.params(index())) do
		T.eq(p.key:find("^transit_subsidy"), nil, "no param: " .. p.key)
	end
	local mj = G.modJson(index())
	T.eq(mj:find("transit_subsidy", 1, true), nil, "nothing in mod.json")
	T.eq(T.registry.options(index(), {}).transit_subsidy.enabled, false, "a new game reads it as off")
	for _, lang in ipairs({ "en", "ja" }) do
		local d = G.description(index(), lang)
		T.eq(d:find(ts.name[lang], 1, true), nil, lang .. ": not named")
		T.eq(d:find(lang == "ja" and "補助" or "ubsid", 1, true), nil, lang .. ": no subsidy at all")
	end
	-- a hidden feature must be off by default
	local errs = T.registry.validate({ id = "x", name = { ja = "x", en = "x" }, hidden = true }, "x")
	T.truthy(#errs > 0 and table.concat(errs):find("hidden", 1, true), table.concat(errs, "; "))
	T.eq(#T.registry.validate({ id = "x", name = { ja = "x", en = "x" }, hidden = true, defaultEnabled = false }, "x"), 0)
end)

T.test("description: a feature off by default is left out of the list and named in the notes", function()
	local list = index()
	for _, lang in ipairs({ "en", "ja" }) do
		local d = G.description(list, lang)
		local notes = d:sub((d:find(G.META[lang].notesHeading, 1, true)))
		for id in pairs(OFF_BY_DEFAULT) do
			local dev = T.feature(id)
			T.eq(d:find("\n- " .. dev.name[lang], 1, true), nil, lang .. " not listed by name: " .. id)
			T.truthy(notes:find(dev.name[lang], 1, true), lang .. " named in the notes: " .. id)
		end
	end
	-- two off: both named, nothing for none
	local d = G.description({ { id = "a", name = { ja = "甲", en = "A" }, defaultEnabled = false },
		{ id = "b", name = { ja = "乙", en = "B%1" }, defaultEnabled = false } }, "en")
	T.truthy(d:find('"A", "B%1"', 1, true), d)
	T.eq(G.description({}, "en"):find("for development", 1, true), nil)
end)

T.test("mod.json carries the revision derived from content/core/version.lua", function()
	local v = assert(G.readVersion(T.root))
	T.truthy(G.modJson(index()):find('\n\t"revision": ' .. G.revisionOf(v) .. ",\n", 1, true))
	T.truthy(G.modJson(index(), "1.2.3"):find('\n\t"revision": 10203,\n', 1, true), "explicit version")
end)

-- regression: preRunScript was "" so the game never called preRunFn and
-- price_index's building year table never applied (in-game, 2026-11-16)
T.test("mod.json: pre/run/postRunScript each name a function of mod.script.lua", function()
	local mj = G.modJson(index())
	local fns = T.modScript()
	for _, key in ipairs({ "preRunScript", "runScript", "postRunScript" }) do
		local name = mj:match('\n\t"' .. key .. '": { "fileName": "([^"]*)" },\n')
		T.truthy(name, key .. " missing")
		local fn = name:match("^hummer_age_of_mobility::/mod%.script@(%w+)$")
		T.truthy(fn, key .. " fileName " .. name)
		T.eq(fn, key:gsub("Script$", "Fn"), key)
		T.eq(type(fns[fn]), "function", "mod.script.lua has no " .. fn)
	end
end)

T.test("mod.io limits: name 50, summary 250, description 50000 characters", function()
	local list = index()
	T.truthy(chars(G.META.en.name) <= 50, "name")
	local summary = G.META.en.summary .. " / " .. G.META.ja.summary
	T.truthy(chars(summary) <= 250, "summary " .. chars(summary))
	-- bytes too: the in-game uploader has only been tried with a 236-byte summary
	T.truthy(#summary <= 250, "summary bytes " .. #summary)
	T.truthy(chars(G.description(list, "en") .. G.description(list, "ja")) <= 50000, "description")
	T.eq(chars("モビ"), 2); T.eq(chars("ab"), 2)
end)

-- published titles are English only (Japanese goes in the summary and the
-- description); mod.io allows a 50-character name and a 250-character summary
T.test("title: English only in modinfo.json and in every language's mod_name", function()
	local text = G.modinfoJson(index())
	local name = text:match('\n    "name": "([^"]*)",\n')
	T.truthy(name, "modinfo.json name")
	T.eq(name, G.META.en.name)
	local summary = text:match('\n    "summary": "([^"]*)",\n')
	T.truthy(summary, "modinfo.json summary")
	T.truthy(chars(summary) <= 250, "summary " .. chars(summary))
	local sj = G.readFile(T.root .. "/strings.json")
	local names = {}
	for lang, n in sj:gmatch('"([%w_]+)"%s*:%s*{%s*"mod_name"%s*:%s*"([^"]*)"') do names[lang] = n end
	for _, lang in ipairs({ "en", "ja" }) do T.eq(G.META[lang].name, G.META.en.name, lang .. " META name") end
	local n = 0
	for lang, v in pairs(names) do
		n = n + 1
		T.eq(v, G.META.en.name, lang .. " mod_name")
	end
	-- every language of the game, so a row the pattern misses fails here
	T.eq(n, #dofile(T.root .. "/content/core/l10n.lua").LANGS, "mod_name rows found")
	for _, v in ipairs({ name, G.META.en.name, G.META.ja.name }) do
		-- printable ASCII only: no Japanese (or other non-ASCII) letters, e.g. （ ）
		T.eq(v:find("[^\32-\126]"), nil, "non-ASCII in title: " .. v)
		T.truthy(chars(v) <= 50, "name " .. chars(v))
	end
end)

local IPD = {
	en = { "Industry Pollution Display (mod.io 6536959): ", "depot and maintenance building windows", "shows pollution and noise as numbers in the industry window" },
	ja = { "Industry Pollution Display（mod.io 6536959）：", "車庫・メンテナンス設備のウィンドウ", "この MOD が変えた後の値が見えます。" },
}
-- town buildings no longer pollute (D-20261119-02), so the line that IPD
-- does not show their pollution went with them
local IPD_GONE = { en = "Town buildings' pollution is not shown.", ja = "町の建物の公害は出ません。" }
-- the READMEs name the recommended mods in one line each language (decided
-- 2026-11-18: IPD added to the recommended list, README too)
T.test("READMEs: the recommended mods, IPD among them", function()
	local want = {
		["README.md"] = { "**Recommended with:**", "Public Roads (mod.io 6460963)", "Speed Limit Tool (mod.io 6432974)",
			"Industry Pollution Display (mod.io 6536959), which shows the pollution and noise of industries, depots and maintenance buildings as numbers" },
		["README.ja.md"] = { "**併用をおすすめする MOD:**", "Public Roads（mod.io 6460963）", "Speed Limit Tool（mod.io 6432974）",
			"Industry Pollution Display（mod.io 6536959。産業と車庫・メンテナンス設備の公害と騒音が数字で見えます）" },
	}
	for p, phrases in pairs(want) do
		local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close()
		for _, phrase in ipairs(phrases) do T.truthy(s:find(phrase, 1, true), p .. ": " .. phrase) end
	end
end)

-- the credits (ship rework stage 2): the motor launch is AoM's own model
-- under MIT, in aom-model's words; the small ferry, the yard's module and
-- its icon are copies or edits of base's and listed as not under MIT, in
-- both READMEs and in LICENSE; the container event's picture is one of the
-- event pictures LICENSE takes out of MIT
T.test("READMEs and LICENSE: the ship rework's credits", function()
	local function read(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
	local function section(s, head)
		local from = assert(s:find(head, 1, true), head)
		local to = s:find("\n### ", from, true) or #s
		return s:sub(from, to)
	end
	local en = section(read("README.md"), "## Credits and licence")
	local ja = section(read("README.ja.md"), "## クレジットとライセンス")
	T.truthy(en:find("\n- Motor Launch: an original 3D model made for Age of Mobility. Its shape follows sales photos and published dimensions of a 1929 commuter launch; the photos were used only as reference and are not included.\n", 1, true), "en: the motor launch")
	T.truthy(ja:find("\n- 快速艇: Age of Mobility のために作った自作の 3D モデルです。形は 1929 年の通勤艇の売り出しの写真と公表された寸法を参考にしました。写真は参考に使っただけで、MOD には含めていません。\n", 1, true), "ja: 快速艇")
	local copies = {
		"content/vehicle/ship/aom_ferry_small/aom_ferry_small.mdl",
		"content/stations/water/aom_container_yard.module.lua",
		"content/stations/water/aom_container_yard@2x.tga",
	}
	local function notMitLine(s, marker)
		for line in s:gmatch("[^\n]+") do if line:find(marker, 1, true) then return line end end
	end
	local enLine = assert(notMitLine(en, "**not** under MIT"), "en: the not-MIT line")
	local jaLine = assert(notMitLine(ja, "MIT の対象**外**"), "ja: the not-MIT line")
	local lic = read("LICENSE")
	local copiesFrom = assert(lic:find("are not under the MIT licence above. They belong to Urban", 1, true))
	local licCopies = lic:sub(copiesFrom)
	for _, f in ipairs(copies) do
		T.truthy(enLine:find("`" .. f .. "`", 1, true), "en not MIT: " .. f)
		T.truthy(jaLine:find("`" .. f .. "`", 1, true), "ja not MIT: " .. f)
		T.truthy(licCopies:find("- " .. f, 1, true), "LICENSE not MIT: " .. f)
		local fh = io.open(f, "rb"); T.truthy(fh, "in the mod: " .. f); if fh then fh:close() end
	end
	-- the motor launch is not among the copies
	T.eq(enLine:find("aom_planing_launch", 1, true), nil)
	T.eq(jaLine:find("aom_planing_launch", 1, true), nil)
	T.truthy(lic:find("content/features/ship_rework/event_art.tga) are not under the MIT licence", 1, true), "LICENSE: the container event's picture")
end)

local function hasIPD(text, lang)
	for _, phrase in ipairs(IPD[lang]) do
		T.truthy(text:find(phrase, 1, true), lang .. " recommended IPD: " .. phrase)
	end
	T.eq(text:find(IPD_GONE[lang], 1, true), nil, lang .. " recommended IPD: " .. IPD_GONE[lang])
end

T.test("description: every feature of the index by its name and line, in both languages", function()
	local list = index()
	for _, lang in ipairs({ "en", "ja" }) do
		local d = G.description(list, lang)
		for _, f in ipairs(list) do
			local line = G.META.features[f.id]
			if f.hidden then
				T.eq(d:find(f.name[lang], 1, true), nil, lang .. " hidden, not named: " .. f.id)
			else
				T.truthy(d:find((f.defaultEnabled == false and "" or "- ") .. f.name[lang], 1, true), lang .. " name of " .. f.id)
				if line then T.truthy(d:find(line[lang], 1, true), lang .. " line of " .. f.id) end
			end
		end
		T.truthy(d:find("6460963", 1, true) and d:find("6432974", 1, true), lang .. " recommended mods")
		hasIPD(d, lang)
		T.truthy(d:find(G.META.license, 1, true), lang .. " licence")
	end
end)

T.test("description: no line for a feature that is not in the index; a feature without a line is listed by name", function()
	local listed = {}
	for _, f in ipairs(index()) do listed[f.id] = true end
	for id, line in pairs(G.META.features) do
		T.truthy(listed[id], "META.features." .. id .. " is not in the index")
		T.truthy(type(line.ja) == "string" and type(line.en) == "string", id .. " ja / en")
	end
	local d = G.description({ { id = "new_one", name = { ja = "新機能", en = "New one" } } }, "en")
	T.truthy(d:find("\n- New one\n", 1, true), "name only")
	T.eq(G.description({}, "ja"):find("\n- 産業", 1, true), nil, "empty index: no feature lines")
end)

T.test("strings.json: mod_name and mod_desc per language", function()
	local sj = G.stringsJson(index())
	for _, lang in ipairs({ "en", "ja" }) do
		T.truthy(sj:find('"mod_name": ' .. G.str(G.META[lang].name), 1, true), lang .. " mod_name")
		T.truthy(sj:find('"mod_desc": ' .. G.str(G.description(index(), lang)), 1, true), lang .. " mod_desc")
	end
end)

-- only the features with a line in META.features: a new feature committed
-- with tools/commit_feature.sh must not fail here; the integrator adds its
-- line and its docs row together
T.test("docs/modio_description.md: every described feature, the recommended mods and the licence in both sections", function()
	local text = assert(G.readFile(T.root .. "/docs/modio_description.md"), "docs/modio_description.md")
	local list = index()
	local described = 0
	for _, lang in ipairs({ "en", "ja" }) do
		local s = section(text, lang)
		for _, f in ipairs(list) do
			if G.META.features[f.id] then
				described = described + 1
				T.truthy(s:find("| " .. f.name[lang] .. " |", 1, true), lang .. " table row of " .. f.id)
			end
		end
		T.truthy(s:find("6460963", 1, true) and s:find("6432974", 1, true), lang .. " recommended mods")
		hasIPD(s, lang)
		local licence = (lang == "ja" and "ライセンス：" or "License: ") .. G.META.license
		T.truthy(s:find("\n" .. licence, 1, true), lang .. " licence line")
	end
	T.truthy(described > 0, "some features described")
end)

T.test("commit_feature.sh stages every generated file", function()
	local sh = assert(G.readFile(T.root .. "/tools/commit_feature.sh"))
	local line = assert(sh:match("\ngenerated=%(([^)]*)%)"), "generated=(...) line")
	local listed = {}
	for g in line:gmatch("%S+") do listed[#listed + 1] = g end
	T.eq(table.concat(listed, " "), table.concat(G.GENERATED, " "))
end)

T.test("_metadata/0.png: the cover the in-game uploader requires, 1920x1080 PNG under 8 MB", function()
	local png = assert(G.readFile(T.root .. "/_metadata/0.png"), "_metadata/0.png")
	T.eq(png:sub(1, 8), "\137PNG\r\n\26\n", "PNG signature")
	local function u32(i) local a, b, c, d = png:byte(i, i + 3); return ((a * 256 + b) * 256 + c) * 256 + d end
	T.eq(png:sub(13, 16), "IHDR")
	T.eq(u32(17), 1920, "width"); T.eq(u32(21), 1080, "height")
	T.truthy(#png < 8 * 1024 * 1024, "mod.io logo limit")
end)

-- the wording rules over every text a player reads (not only the AoM
-- window's): "バニラのまま" is banned (say "バニラと同じ" or "バニラの値"),
-- and the pollution rating is vanilla's town-area total again
-- (D-20261118-01), so nothing says homes breathe it or a buffer green goes
-- by homes
T.test("wording: no banned phrase in strings.json, modio_description or the READMEs", function()
	for _, p in ipairs({ "strings.json", "docs/modio_description.md", "README.md", "README.ja.md" }) do
		local f = assert(io.open(T.root .. "/" .. p, "rb"))
		local s = f:read("*a"); f:close()
		for _, w in ipairs({ "バニラのまま", "浴び", "住宅のそば", "breathe", "by homes" }) do
			T.eq(s:find(w, 1, true), nil, p .. ": " .. w)
		end
	end
end)

-- AoM is for a new game (D-20261122-09): what players read neither tells
-- how it goes when added to a game in progress nor says a setting change
-- needs a restart (settings are read when a save loads, no restart needed);
-- the notes say to start a new game instead
local NEW_GAME_ONLY_BANNED = { "再起動後", "after a restart", "既存のセーブ", "existing save",
	"初めて入れたセーブ", "a save AoM is added to", "a save the mod is added to", "途中のセーブ",
	"次の更新から", "from the next update", "これから出る産業", "placed from then on",
	"までバニラの値のまま", "until rebuilt", "再起動していない", "not restarted",
	"新しく建てた駅から", "built from then on" }
T.test("wording: a new game only, no mid-game install or restart notes in what players read", function()
	for _, p in ipairs({ "strings.json", "mod.json", "_metadata/modinfo.json", "docs/modio_description.md", "README.md", "README.ja.md" }) do
		local s = assert(G.readFile(T.root .. "/" .. p), p)
		for _, w in ipairs(NEW_GAME_ONLY_BANNED) do
			T.eq(s:find(w, 1, true), nil, p .. ": " .. w)
		end
	end
	local note = {
		ja = "新しいゲームで始めてください。ゲームの途中での導入は想定しておらず、おすすめしません。",
		en = "Start a new game with this mod. It is not designed to be added to a game already in progress, and doing so is not recommended.",
	}
	for _, lang in ipairs({ "en", "ja" }) do
		T.eq(G.META[lang].notes[1], note[lang], lang .. " first note")
	end
	local docs = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	T.truthy(section(docs, "en"):find("\n- Start a **new game** with this mod. It is not designed to be added to a game already in progress, and doing so is not recommended.\n", 1, true), "docs en")
	T.truthy(section(docs, "ja"):find("\n- **新しいゲーム**で始めてください。ゲームの途中での導入は想定しておらず、おすすめしません。\n", 1, true), "docs ja")
	T.truthy(G.readFile(T.root .. "/README.ja.md"):find("**新しいゲーム**で始めてください。ゲームの途中での導入は想定しておらず、おすすめしません。", 1, true), "README.ja.md")
	T.truthy(G.readFile(T.root .. "/README.md"):find("Start a **new game** with this mod. It is not designed to be added to a game already in progress, and doing so is not recommended.", 1, true), "README.md")
end)

-- the ship rework once said cargo ships and tankers get the speed of their
-- era, though only three ships had their speed changed (all slowed)
T.test("wording: the ship rework names the capacity of the era, not its speed", function()
	for _, p in ipairs({ "strings.json", "_metadata/modinfo.json", "docs/modio_description.md", "README.md", "README.ja.md", "CHANGELOG.md" }) do
		local s = assert(G.readFile(T.root .. "/" .. p), p):gsub("%s+", " ")
		for _, w in ipairs({ "capacity and speed of", "積載量と速さ" }) do
			T.eq(s:find(w, 1, true), nil, p .. ": " .. w)
		end
	end
end)

-- the mod description once kept the old upgrade counts (pollution control
-- six levels to 2010, boost three) after both became seven
T.test("description: industry upgrade level counts match the cards", function()
	local line = G.META.features.industry_upgrades
	T.truthy(line.ja:find("1900〜2030年の7レベル", 1, true) and line.ja:find("バニラのブースター、7レベル", 1, true), "ja seven levels")
	T.truthy(line.en:find("seven levels, 1900 to 2030", 1, true) and line.en:find("a vanilla booster, seven levels", 1, true), "en seven levels")
	for _, w in ipairs({ "6レベル", "2010年の", "six levels", "ブースター、3レベル", "a vanilla booster, three levels" }) do
		T.eq(line.ja:find(w, 1, true) or line.en:find(w, 1, true), nil, w)
	end
end)

-- strawberries once had no line, so the mod description and the docs
-- table (whose rows follow META.features) left it out; perf_meter, off by
-- default now, has none (it is named in the notes)
T.test("description: strawberries has its line, perf_meter none", function()
	T.eq(G.META.features.perf_meter, nil)
	for _, id in ipairs({ "strawberries" }) do
		local line = G.META.features[id]
		T.truthy(line and line.ja ~= "" and line.en ~= "", id)
	end
end)

-- the development settings are left out of the feature list (off by
-- default); the docs' notes say so in both languages, as the mod
-- description does, with the names in index order
T.test("docs/modio_description.md: the note on the development settings in both sections", function()
	local text = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	local dev, perfMeter = T.feature("dev_tests"), T.feature("perf_meter")
	local expect = {
		en = '- Development settings, off by default (leave them off for normal play): "Development test tools", "Processing time meter".',
		ja = "- 設定の「開発用の試験の機能」「処理時間の計測」は開発用です（初期値はオフ）。ふだんのプレイではオフのままにしてください。",
	}
	for _, lang in ipairs({ "en", "ja" }) do
		local names = lang == "ja" and (dev.name.ja .. "」「" .. perfMeter.name.ja) or (dev.name.en .. '", "' .. perfMeter.name.en)
		local note = G.META[lang].offNote:gsub("{1}", names)
		T.eq("- " .. note, expect[lang], lang .. " note as worded")
		T.truthy(section(text, lang):find("\n- " .. note, 1, true), lang)
		T.truthy(G.description(index(), lang):find("\n- " .. note, 1, true), lang .. " mod description")
	end
end)

-- prospecting_off (D-20261119-07) has its line: vanilla's prospecting gone,
-- raw industries from the Prospecting tab
T.test("description: prospecting_off has its line", function()
	local line = G.META.features.prospecting_off
	T.truthy(line and line.ja:find("資源調査", 1, true) and line.en:find("Prospecting", 1, true))
	T.eq(G.META.features.prospection_cooldown, nil, "the retired feature has no line")
end)

-- player-facing Japanese says 初期設定 for a setting's default (as the
-- docs' tables do), never 既定
T.test("strings.json and the docs: 初期設定, not 既定", function()
	for _, p in ipairs({ "strings.json", "docs/modio_description.md", "README.ja.md" }) do
		local s = assert(G.readFile(T.root .. "/" .. p), p)
		T.eq(s:find("既定", 1, true), nil, p)
	end
end)

-- a game rule's penalty is ペナルティ in Japanese, never 罰 (decided
-- 2026-11-18: "「ペナルティ」のことを日本語訳版で「罰」と表すのはニュアンスが違う");
-- left only: 罰則 of the 1970s speed law in the era text, and the idiom
-- 罰ゲーム in README.ja.md (not a game rule)
local PENALTY_OK = { "罰則のない“推奨速度”", "罰ゲーム" }
T.test("player-facing files, the docs and the texts' sources: ペナルティ, not 罰", function()
	local files = { "strings.json", "README.ja.md", "_metadata/modinfo.json", "tools/generate.lua" }
	local p = io.popen('cd "' .. T.root .. '" && find docs content -name "*.md" -o -name "*.lua" | sort')
	for f in p:lines() do files[#files + 1] = f end
	p:close()
	T.truthy(#files > 20, "the files were listed")
	for _, f in ipairs(files) do
		local s = assert(G.readFile(T.root .. "/" .. f), f)
		for _, ok in ipairs(PENALTY_OK) do s = s:gsub(ok, "") end
		T.eq(s:find("罰", 1, true), nil, f)
	end
	-- a new 罰則 elsewhere is caught too
	local probe = ("遅れても罰則はありません"):gsub(PENALTY_OK[1], "")
	T.truthy(probe:find("罰", 1, true))
end)

-- industry_spawn_weights came in without a line, as the retired
-- prospection_cooldown had: the mod description listed it by name only,
-- the docs had no row
T.test("description: industry_spawn_weights has its line", function()
	local line = G.META.features.industry_spawn_weights
	T.truthy(line and line.ja:find("産業", 1, true) and line.en:find("industries", 1, true))
end)

-- the docs rows of these two carry the feature's own description, so a
-- change of the description must reach the docs
T.test("docs/modio_description.md: industry_spawn_weights and prospecting_off rows are their descriptions", function()
	local text = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	for _, id in ipairs({ "industry_spawn_weights", "prospecting_off" }) do
		local f = T.feature(id)
		for _, lang in ipairs({ "en", "ja" }) do
			T.truthy(section(text, lang):find("| " .. f.name[lang] .. " | " .. f.description[lang] .. " |", 1, true), id .. " " .. lang)
		end
	end
end)

-- the telemetry mod is private: what players read (the settings, the mod
-- list, mod.io, the READMEs) never names it (D-20261119-19)
T.test("published texts: no private telemetry mod named", function()
	for _, p in ipairs({ "strings.json", "mod.json", "_metadata/modinfo.json", "docs/modio_description.md", "README.md", "README.ja.md", "CHANGELOG.md" }) do
		local text = assert(G.readFile(T.root .. "/" .. p), p)
		T.eq(text:find("hummer_telemetry", 1, true), nil, p)
		T.eq(text:find("記録 MOD", 1, true), nil, p)
	end
end)

-- the development settings sit together in the settings (index order):
-- the test tools, then the processing time meter
T.test("mod.json: the processing time meter right after the development test tools", function()
	local text = assert(G.readFile(T.root .. "/mod.json"))
	local a = text:find('"key": "dev_tests"', 1, true)
	local b = text:find('"key": "perf_meter"', 1, true)
	T.truthy(a and b and a < b, "order")
	local between = text:sub(a + 1, b - 1)
	T.eq(between:find('"key":', 1, true), nil, "nothing between them")
end)

-- the docs' line under the features heading says what featuresHeading says
T.test("docs/modio_description.md: the features heading line names the development settings", function()
	local text = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	T.truthy(section(text, "en"):find("on by default, except the development settings in the Notes.", 1, true), "en")
	T.truthy(section(text, "ja"):find("開発用のものを除き、初期値はオンです。", 1, true), "ja")
	T.truthy(G.META.en.featuresHeading:find("except the development settings", 1, true), "en heading")
	T.truthy(G.META.ja.featuresHeading:find("開発用のものを除き", 1, true), "ja heading")
	local log = assert(G.readFile(T.root .. "/CHANGELOG.md"))
	T.eq(log:find("except the development test tools", 1, true), nil, "CHANGELOG")
end)

-- the ship rework in the public texts (aom-text's draft, approved
-- 2026-11-24): each text sits where the draft puts it, and the yard's
-- multiplier the texts quote is typed by hand, so it must follow
-- M.YARD.loadSpeedModifier in table.lua (change the texts with the table)
T.test("public texts: the ship rework in its places, the yard's multiplier from table.lua", function()
	local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
	local x = tostring(tbl.YARD.loadSpeedModifier)
	local function before(s, a, b, what)
		local i, j = s:find(a, 1, true), s:find(b, 1, true)
		T.truthy(i and j and i < j, what)
	end
	local docs = assert(G.readFile(T.root .. "/docs/modio_description.md"))
	local en, ja = section(docs, "en"), section(docs, "ja")
	before(en, "- **Europe, North America and Japan (cultural region).**", "- **Big ships are cheap to run but slow in port.**", "en: what changes, after the cultural region")
	before(en, "- **Big ships are cheap to run but slow in port.**", "- **Era introductions.**", "en: what changes, before the era introductions")
	before(ja, "- **欧州・北米・日本（文化圏）。**", "- **大きい船は割安、ただし港で長く止まる。**", "ja: 何が変わるか、文化圏の後")
	before(ja, "- **大きい船は割安、ただし港で長く止まる。**", "- **時代紹介。**", "ja: 何が変わるか、時代紹介の前")
	T.truthy(en:find("where goods cargo loads " .. x .. " times as fast", 1, true), "en table row: x" .. x)
	T.truthy(ja:find("商品貨物の積込速度が" .. x .. "倍", 1, true), "ja table row: " .. x .. "倍")
	T.truthy(G.META.features.ship_rework.en:find("goods cargo loads " .. x .. " times as fast", 1, true), "META en: x" .. x)
	T.truthy(G.META.features.ship_rework.ja:find("商品貨物の積込速度" .. x .. "倍", 1, true), "META ja: " .. x .. "倍")
	local log = assert(G.readFile(T.root .. "/CHANGELOG.md"))
	T.truthy(log:find("food loads " .. x .. " times", 1, true), "CHANGELOG: x" .. x)
	-- the pillar between the cultural region and the era introductions
	for _, lang in ipairs({ "en", "ja" }) do
		local p = G.META[lang].pillars
		local ship = lang == "ja" and "船と港：" or "Ships and ports: "
		local at
		for i, s in ipairs(p) do if s:sub(1, #ship) == ship then at = i end end
		T.truthy(at and at > 1 and at < #p, lang .. " pillar")
		if at then
			T.truthy(p[at - 1]:find(lang == "ja" and "^文化圏：" or "^Cultural region: "), lang .. " pillar after the cultural region")
			T.truthy(p[at + 1]:find(lang == "ja" and "^時代紹介と AoM ウィンドウ：" or "^Era introductions and the AoM window: "), lang .. " pillar before the era introductions")
		end
	end
	before(G.readFile(T.root .. "/README.md"), "- **Economy over time.**", "- **Ships and ports.**", "README.md: after the economy")
	before(G.readFile(T.root .. "/README.md"), "- **Ships and ports.**", "Every feature can be switched", "README.md: before the settings paragraph")
	before(G.readFile(T.root .. "/README.ja.md"), "- **時代とともに変わる経済。**", "- **船と港。**", "README.ja.md: 経済の後")
	before(G.readFile(T.root .. "/README.ja.md"), "- **船と港。**", "どの機能も MOD の設定で", "README.ja.md: 設定の段落の前")
	before(log, "- Economy over time:", "- A ship rework:", "CHANGELOG: after the economy")
	before(log, "- A ship rework:", "- Strawberries, a fresh cargo,", "CHANGELOG: before strawberries")
end)

-- the first release drops "provisional" from what the player reads: the
-- mod.io text opens by saying the numbers are still being tuned, so a few
-- values marked provisional would make the rest read as settled. Checked
-- in the generated strings (every setting's name, tooltip and value) and
-- the published texts; code comments are not read by the player
T.test("player texts: no value is called provisional", function()
	local function read(p)
		local fh = assert(io.open(T.root .. "/" .. p, "rb"))
		local s = fh:read("*a")
		fh:close()
		return s
	end
	for _, p in ipairs({ "strings.json", "_metadata/modinfo.json", "docs/modio_description.md",
			"README.md", "README.ja.md", "CHANGELOG.md" }) do
		local s = read(p)
		for _, w in ipairs({ "仮の値", "仮のもの", "（仮）", "、仮）", "provisional", "Provisional" }) do
			T.eq(s:find(w, 1, true), nil, p .. ": " .. w)
		end
	end
end)
