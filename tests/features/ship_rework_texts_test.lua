-- ship_rework stage 2: the approved words (2026-11-23) as the game gets
-- them. The ferry's and the launch's names and descriptions, the
-- container yard's (its goods factor filled in from the table), the
-- sentence the three container ships' descriptions get (notes.lua, while
-- ship_rework is on only), and the ones the roles by the speed in port add
-- (D-20261124-09, approved 2026-11-24: the bulk-only Votrans, the five
-- general cargo ships, the three fishing boats) and the 1966 event (event_text.lua, its tooltip
-- through aom_window/events.lua). The expected words are copied here
-- letter for letter, so any change to them shows.
local T = ...

local f = T.feature("ship_rework")
local tbl = require "hummer_age_of_mobility::/features/ship_rework/table.lua"
local yard = require "hummer_age_of_mobility::/features/ship_rework/yard.lua"
local notes = require "hummer_age_of_mobility::/features/ship_rework/notes.lua"
local apply = require "hummer_age_of_mobility::/features/ship_rework/apply.lua"
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
local registry = require "hummer_age_of_mobility::/core/registry.lua"

local EVENT_TEXT = "hummer_age_of_mobility::/features/ship_rework/event_text.lua"
local YARD_LUA = "hummer_age_of_mobility::/features/ship_rework/yard.lua"
local BASE = apply.BASE_MODULES[1]

local function readFile(path)
	local fh = assert(io.open(path, "r"))
	local s = fh:read("*a")
	fh:close()
	return s
end

local function sub(s, n) return (s:gsub("{1}", tostring(n))) end

local X = tbl.YARD.loadSpeedModifier

-- the approved words; {1} is the yard's goods factor
local WANT = {
	ferry_small_name = { ja = "小型連絡船", en = "Small Ferry" },
	ferry_small_desc = {
		ja = "岸や島、漁場や石油プラットフォームへ、少人数の乗客を運ぶ小さな旅客船です。",
		en = "A small passenger boat that carries a handful of people to shores, islands, fishing grounds and oil platforms.",
	},
	planing_launch_name = { ja = "快速艇", en = "Motor Launch" },
	planing_launch_desc = {
		ja = "速度が上がると船体が水面から持ち上がり、滑るように走る旅客艇です。小型連絡船より速く、少し多く乗れます。",
		en = "A passenger launch whose hull lifts and skims over the water at speed: faster than the small ferry, with a few more seats.",
	},
	yard_name = { ja = "コンテナヤード", en = "Container Yard" },
	yard_desc = {
		ja = "大型船だけが着ける船着場です。商品貨物（本・衣類・工具・食料など）の積込速度が {1}倍になり（荷下ろしも同じ）、ばら積み貨物は積込速度が下がります。旅客は扱いません。",
		en = "Landing for large ships only. Goods cargo (books, clothes, tools, food and the like) loads {1} times as fast here, unloading too; bulk cargo loads more slowly. No passengers.",
	},
	goods_note_tora_typ = {
		ja = "この MOD では、商品貨物だけを運ぶコンテナ船です。",
		en = "In this mod it is a container ship that carries goods cargo only.",
	},
	goods_note_virgo_universal = {
		ja = "この MOD では、コンテナを積んだはしけ船を押し、商品貨物だけを運びます。",
		en = "In this mod it pushes container barges and carries goods cargo only.",
	},
	goods_note_yara_birkeland = {
		ja = "この MOD では、商品貨物だけを運びます。",
		en = "In this mod it carries goods cargo only.",
	},
	bulk_note_votrans_universal = {
		ja = "この MOD では、ばら積み貨物だけを運びます。",
		en = "In this mod it carries bulk cargo only.",
	},
	general_note = {
		ja = "いろいろな貨物を積めるので、この MOD では港での積み下ろしに時間がかかります。",
		en = "It takes many kinds of cargo, so in this mod it is slow to load and unload in port.",
	},
	fish_note = {
		ja = "この MOD では、魚だけを運ぶ漁船です。積める量を増やし、港での積み下ろしも速くしてあります。",
		en = "In this mod it is a fishing boat for fish only; it carries more and loads and unloads faster.",
	},
}

local GAME = {
	ja = {
		"港にコンテナヤードを建てられるようになります。",
		"コンテナヤードでは、商品貨物（本・衣類・工具・食料など）の積込速度が {1}倍になります。着けられるのは大型船だけです。",
		"ばら積み貨物は、コンテナヤードでは積込速度が下がります。",
		"この年から、商品貨物だけを運ぶコンテナ船のトラ・コースター・シップが買えます。",
	},
	en = {
		"Container yards can now be added to ports.",
		"At a container yard, goods cargo (books, clothes, tools, food and the like) loads {1} times as fast. Only large ships can berth there.",
		"Bulk cargo loads more slowly at a container yard.",
		"The Tora Coaster Ship, a container ship for goods cargo only, is available from this year.",
	},
}

------------------------------------------------------------------------
-- the feature's strings (strings.json)
------------------------------------------------------------------------

T.test("texts: every stage 2 key has the approved ja and en, the yard's factor filled in", function()
	for k, want in pairs(WANT) do
		local s = f.strings[k]
		T.truthy(s, k)
		for _, lang in ipairs({ "ja", "en" }) do
			T.eq(s[lang], sub(want[lang], X), k .. "." .. lang)
			T.eq(s[lang]:find("{", 1, true), nil, k .. "." .. lang .. ": no placeholder left")
		end
	end
end)

T.test("texts: strings.json carries every stage 2 key, ja and en", function()
	local json = readFile(T.root .. "/strings.json")
	for k, want in pairs(WANT) do
		local key = registry.stringKey("ship_rework", k)
		T.truthy(json:find('"' .. key .. '"', 1, true), "strings.json: " .. key)
		for _, lang in ipairs({ "ja", "en" }) do
			-- (the JSON escapes no character these texts have)
			T.truthy(json:find('"' .. sub(want[lang], X) .. '"', 1, true), "strings.json: " .. k .. "." .. lang)
		end
	end
end)

T.test("yard: the factor is the table's, not written in the text", function()
	T.eq(X, 8, "the first draft's factor (change here with the table)")
	for _, lang in ipairs({ "ja", "en" }) do
		T.truthy(yard.YARD_DESC[lang]:find("{1}", 1, true), lang .. ": the source keeps {1}")
		T.eq(yard.YARD_DESC[lang]:find("8", 1, true), nil, lang .. ": no 8 in the source")
	end
	-- another factor in the table: the text follows it
	local old = tbl.YARD.loadSpeedModifier
	package.loaded[YARD_LUA] = nil
	tbl.YARD.loadSpeedModifier = 5
	local ok, y = pcall(require, YARD_LUA)
	tbl.YARD.loadSpeedModifier = old
	package.loaded[YARD_LUA] = yard
	T.truthy(ok, tostring(y))
	T.eq(y.STRINGS.yard_desc.ja, sub(WANT.yard_desc.ja, 5))
	T.eq(y.STRINGS.yard_desc.en, sub(WANT.yard_desc.en, 5))
end)

------------------------------------------------------------------------
-- the container ships' sentence (notes.lua)
------------------------------------------------------------------------

local VANILLA = {
	tora_typ = "Often found in the North and Baltic Seas, this class of small, versatile coaster ships was built for regional cargo transport on short sea routes.",
	virgo_universal = "Designed specifically for pushing river barges, this towboat belongs to a seven-ship fleet whose members are all named after the signs of the zodiac.",
	yara_birkeland = "This electric container ship was developed for short sea shipping with low emissions. It is planned to be the world's first unmanned surface vessel.",
}

-- the ships the roles by the speed in port give a sentence, by file name:
-- its key in WANT (vanilla's text stood in for by a made-up one)
local ROLE = {
	votrans_universal = "bulk_note_votrans_universal",
	wilhelm_v02 = "general_note",
	dunara_castle = "general_note",
	sydfart = "general_note",
	terra_nova = "general_note",
	wopper = "general_note",
	british_columbia = "fish_note",
	kakadua = "fish_note",
	baltica = "fish_note",
}
for name in pairs(ROLE) do VANILLA[name] = "Vanilla's description of " .. name .. "." end

local function file(name) return "::/vehicle/ship/" .. name .. "/" .. name .. ".mdl" end

-- a goods ship as the modifier sees it: priced by base, the description
-- already translated by the .mdl's _
local function ship(name)
	local function lc(classes)
		return { cargoEntry = { capacity = 320, loadIndicator = "", seats = {},
			cargoTypeSet = { cargoClassesExcluded = {}, cargoClassesIncluded = classes, cargoTypesExcluded = {}, cargoTypesIncluded = {} } },
			toHide = {} }
	end
	return { metadata = {
		availability = { yearFrom = 1970, yearTo = 0 },
		cost = { price = 100000 },
		description = { name = name, description = VANILLA[name] },
		maintenance = { lifespan = 36525, runningCosts = 10000 },
		transportVehicle = { carrier = "WATER", loadSpeed = 25,
			compartments = { { loadConfigs = { lc({ "GOODS" }), lc({ "BULK" }) } } } },
		waterVehicle = { topSpeed = 40 / 3.6, weightMaxPayload = 0 },
	} }
end

local function fakeBase()
	return { addCostMetadata = function(_fileName, data)
		local md = data.metadata
		if md.cost.price < 0 then md.cost.price = 1000 end
		if md.maintenance.runningCosts < 0 then md.maintenance.runningCosts = 100 end
		return data
	end }
end

-- the ship through the modifier the dispatcher installs (on or off);
-- returns the data and whether a loadModel modifier was installed
local function through(name, enabled)
	local d = ship(name)
	local old = package.loaded[BASE]
	package.loaded[BASE] = fakeBase()
	apply.resetBase()
	local any
	local ok, err = pcall(function()
		local w = T.mock.world()
		T.dispatch.installModifiers({ f }, { ship_rework = { enabled = enabled } }, addModifier)
		any = w.modifiers and w.modifiers.loadModel ~= nil
		d = w.applyModifiers("loadModel", file(name), d)
	end)
	package.loaded[BASE] = old
	apply.resetBase()
	if not ok then error(err, 0) end
	return d, any
end

T.test("notes: on, each container ship's, the Votrans', the five general cargo ships' and the three fishing boats' vanilla description gets its sentence after one space", function()
	for name, v in pairs(VANILLA) do
		local d, any = through(name, true)
		T.eq(any, true, name .. ": on, a loadModel modifier is installed")
		T.eq(d.metadata.description.description, v .. " " .. WANT[ROLE[name] or ("goods_note_" .. name)].en, name)
		T.eq(d.metadata.description.name, name, name .. ": the name stays")
	end
end)

T.test("notes: a cargo step that fails adds no sentence (the ship is not goods only)", function()
	local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
	local real = cargo.apply
	cargo.apply = function() error("broken for the test") end
	local ok, d = pcall(through, "tora_typ", true)
	cargo.apply = real
	T.truthy(ok, tostring(d))
	T.eq(d.metadata.description.description, VANILLA.tora_typ)
end)

T.test("notes: off, nothing is added", function()
	for name, v in pairs(VANILLA) do
		local d, any = through(name, false)
		T.eq(any, false, name .. ": off, no loadModel modifier")
		T.eq(d.metadata.description.description, v, name)
	end
	-- and the dispatcher installs no loadModel at all while off
	local registered = {}
	T.dispatch.installModifiers({ f }, { ship_rework = { enabled = false } }, function(kind, fn) registered[kind] = fn end)
	T.eq(registered.loadModel, nil)
end)

T.test("notes: the player's language, by the feature's key, joined with no space in ja and one in en and others; once only; other ships untouched", function()
	local row = tbl.rowOf(file("tora_typ"))
	-- _ (the game's) knows the key: its text is taken
	-- the game in Japanese: _ gives the Japanese sentence, and it follows
	-- vanilla's with no space (Japanese puts none between sentences)
	local oldTr, oldApp = _G._, _G.app
	local function language(code)
		_G.app = { getUserProfile = function() return { getLanguage = function() return { code = code } end } end }
	end
	local key = registry.stringKey("ship_rework", "goods_note_tora_typ")
	local ok, err = pcall(function()
		language("ja_JP")
		_G._ = function(k) if k == key then return WANT.goods_note_tora_typ.ja end return k end
		local d = { metadata = { description = { description = "北海やバルト海でよく見られる…建造されました。" } } }
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "北海やバルト海でよく見られる…建造されました。" .. WANT.goods_note_tora_typ.ja)
		-- a second pass on the same data adds nothing
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "北海やバルト海でよく見られる…建造されました。" .. WANT.goods_note_tora_typ.ja)
		-- no translation known to _: strings' own Japanese, still no space
		_G._ = nil
		d = { metadata = { description = { description = "Ja." } } }
		notes.apply(file("virgo_universal"), d, tbl.rowOf(file("virgo_universal")))
		T.eq(d.metadata.description.description, "Ja." .. WANT.goods_note_virgo_universal.ja)
		-- the game in English: one space
		language("en")
		_G._ = function(k) if k == key then return WANT.goods_note_tora_typ.en end return k end
		d = { metadata = { description = { description = "Often seen in the North Sea." } } }
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "Often seen in the North Sea. " .. WANT.goods_note_tora_typ.en)
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "Often seen in the North Sea. " .. WANT.goods_note_tora_typ.en, "once only")
		-- another language (German): one space, as English
		language("de")
		_G._ = function(k) if k == key then return "Im Mod nur Stückgut." end return k end
		d = { metadata = { description = { description = "Ein Küstenschiff." } } }
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "Ein Küstenschiff. Im Mod nur Stückgut.")
		T.eq(notes.joiner("ja"), "")
		T.eq(notes.joiner("en"), " ")
		-- Chinese as Japanese: no space between sentences, but before the
		-- English one (shown until it is translated)
		T.eq(notes.joiner("zh_CN"), "")
		T.eq(notes.joiner("zh_TW", "在本模组中"), "")
		T.eq(notes.joiner("zh_CN", "In this mod"), " ")
		T.eq(notes.joiner("ko", "이 모드에서"), " ")
		language("zh_CN")
		_G._ = function(k) if k == key then return "在本模组中，这是只运商品的集装箱船。" end return k end
		d = { metadata = { description = { description = "常见于北海。" } } }
		notes.apply(file("tora_typ"), d, row)
		T.eq(d.metadata.description.description, "常见于北海。在本模组中，这是只运商品的集装箱船。")
		T.eq(notes.joiner(nil), " ")
	end)
	_G._, _G.app = oldTr, oldApp
	if not ok then error(err, 0) end
	-- a listed ship with no sentence (a tanker, a ship whose role stays),
	-- a ship not in the table, and odd data: left alone, no error
	for _, name in ipairs({ "zoroaster_v03", "herkules_xi_universal", "damen_tanker", "sternwheeler" }) do
		local other = { metadata = { description = { description = "x" } } }
		T.truthy(tbl.rowOf(file(name)), name .. " is in the table")
		T.eq(#notes.apply(file(name), other, tbl.rowOf(file(name))), 0, name)
		T.eq(other.metadata.description.description, "x", name)
	end
	local other = { metadata = { description = { description = "x" } } }
	T.eq(#notes.apply(file("another_mods_ship"), other, tbl.rowOf(file("another_mods_ship"))), 0, "not in the table")
	T.eq(other.metadata.description.description, "x")
	T.eq(#notes.apply(file("tora_typ"), { metadata = {} }, row), 0, "no description table")
	T.eq(#notes.apply(file("tora_typ"), nil, row), 0, "nil data")
	T.eq(#notes.apply(file("tora_typ"), { metadata = { description = {} } }, nil), 0, "no row")
	-- an empty description: the sentence alone
	local empty = { metadata = { description = { description = "" } } }
	notes.apply(file("tora_typ"), empty, row)
	T.eq(empty.metadata.description.description, WANT.goods_note_tora_typ.en)
	-- the three goods sentences are exactly the goods_only rows
	local goods = {}
	for _, r in ipairs(tbl.SHIPS) do if r.cargo == "goods_only" then goods[#goods + 1] = r.file or r.id end end
	table.sort(goods)
	local keys = {}
	for k, v in pairs(notes.KEYS) do if v:find("^goods_note_") then keys[#keys + 1] = k end end
	table.sort(keys)
	T.eq(table.concat(keys, ","), table.concat(goods, ","))
end)

-- the table's rows of a kind, by file name, sorted
local function rowsWhere(pred)
	local r = {}
	for _, row in ipairs(tbl.SHIPS) do if pred(row) then r[#r + 1] = row.file or row.id end end
	table.sort(r)
	return table.concat(r, ",")
end

local function keysOf(key)
	local r = {}
	for k, v in pairs(notes.KEYS) do if v == key then r[#r + 1] = k end end
	table.sort(r)
	return table.concat(r, ",")
end

T.test("notes: each role sentence goes to exactly the table's ships of that role", function()
	-- the general cargo ships: the rows that load slower than vanilla's
	T.eq(keysOf("general_note"), rowsWhere(function(r)
		return r.loadSpeed and r.was and r.was.loadSpeed and r.loadSpeed < r.was.loadSpeed end))
	T.eq(keysOf("general_note"), "dunara_castle,sydfart,terra_nova,wilhelm_v02,wopper")
	T.eq(keysOf("fish_note"), rowsWhere(function(r) return r.cargo == "fish_only" end))
	T.eq(keysOf("bulk_note_votrans_universal"), rowsWhere(function(r) return r.cargo == "bulk_only" end))
	-- every key has its words, and every word has a key
	for k, key in pairs(notes.KEYS) do T.truthy(notes.STRINGS[key], k .. ": " .. key) end
	for key in pairs(notes.STRINGS) do T.truthy(keysOf(key) ~= "", key .. " is used") end
	-- Wilhelm I by its file name: the id alone finds no row
	T.eq(notes.KEYS.wilhelm, nil)
	T.truthy(tbl.rowOf(file("wilhelm_v02")))
end)

T.test("notes: the role sentences in Japanese join with no space, once only; the five share one", function()
	local oldApp = _G.app
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja_JP" } end } end }
	local ok, err = pcall(function()
		for name, key in pairs(ROLE) do
			local d = { metadata = { description = { description = "説明。" } } }
			local row = tbl.rowOf(file(name))
			T.eq(#notes.apply(file(name), d, row), 1, name)
			T.eq(d.metadata.description.description, "説明。" .. WANT[key].ja, name)
			T.eq(#notes.apply(file(name), d, row), 0, name .. ": once only")
			T.eq(d.metadata.description.description, "説明。" .. WANT[key].ja, name)
		end
	end)
	_G.app = oldApp
	if not ok then error(err, 0) end
end)

T.test("notes: a role ship with an empty or missing vanilla description gets the sentence alone", function()
	for _, name in ipairs({ "votrans_universal", "wopper", "baltica" }) do
		for _, desc in ipairs({ "", false }) do
			local d = { metadata = { description = { description = desc or nil } } }
			notes.apply(file(name), d, tbl.rowOf(file(name)))
			-- "" and no text at all alike: the sentence alone, no joiner
			T.eq(d.metadata.description.description, WANT[ROLE[name]].en, name .. " " .. tostring(desc))
		end
	end
end)

T.test("notes: with cargo's FISH_ONLY off the fishing boats get no sentence", function()
	local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
	local old = cargo.FISH_ONLY
	cargo.FISH_ONLY = false
	local ok, err = pcall(function()
		for _, name in ipairs({ "british_columbia", "kakadua", "baltica" }) do
			T.eq(notes.note(tbl.rowOf(file(name)), "en"), nil, name)
			local d = through(name, true)
			T.eq(d.metadata.description.description, VANILLA[name], name)
		end
		-- the others still get theirs
		T.eq(notes.note(tbl.rowOf(file("wopper")), "en"), WANT.general_note.en)
	end)
	cargo.FISH_ONLY = old
	if not ok then error(err, 0) end
end)

T.test("notes: a stats step that fails adds no sentence (the ship is not made slow)", function()
	local stats = require "hummer_age_of_mobility::/features/ship_rework/stats.lua"
	local real = stats.apply
	stats.apply = function() error("broken for the test") end
	local ok, d = pcall(through, "wopper", true)
	local ok2, d2 = pcall(through, "baltica", true)
	stats.apply = real
	T.truthy(ok, tostring(d))
	T.truthy(ok2, tostring(d2))
	T.eq(d.metadata.description.description, VANILLA.wopper)
	T.eq(d2.metadata.description.description, VANILLA.baltica)
end)

-- each sentence needs the part that makes it true (notes.NEEDS): what a
-- ship carries needs cargo, its speed in port stats, the fishing boats'
-- sentence (fish only; more and faster) both. One ship of each role, in
-- the four cases: { stats fails, cargo fails, both work, FISH_ONLY off }
local CASES = {
	-- name, the sentence's key, with stats failing, cargo failing, both
	-- working, FISH_ONLY off (true: the sentence is added)
	{ "tora_typ", "goods_note_tora_typ", true, false, true, true },
	{ "virgo_universal", "goods_note_virgo_universal", true, false, true, true },
	{ "yara_birkeland", "goods_note_yara_birkeland", true, false, true, true },
	{ "votrans_universal", "bulk_note_votrans_universal", true, false, true, true },
	{ "wopper", "general_note", false, true, true, true },
	{ "dunara_castle", "general_note", false, true, true, true },
	{ "baltica", "fish_note", false, false, true, false },
	{ "british_columbia", "fish_note", false, false, true, false },
}

local function broken(modName, fn)
	local m = require("hummer_age_of_mobility::/features/ship_rework/" .. modName .. ".lua")
	local real = m.apply
	m.apply = function() error("broken for the test") end
	local ok, err = pcall(fn)
	m.apply = real
	if not ok then error(err, 0) end
end

local function described(name, want, key, why)
	local d = through(name, true)
	local v = VANILLA[name]
	if want then T.eq(d.metadata.description.description, v .. " " .. WANT[key].en, name .. ": " .. why)
	else T.eq(d.metadata.description.description, v, name .. ": " .. why) end
end

T.test("notes: each sentence on the part that makes it true (stats fails / cargo fails / both work / FISH_ONLY off)", function()
	for _, c in ipairs(CASES) do
		local name, key = c[1], c[2]
		broken("stats", function() described(name, c[3], key, "stats failed") end)
		broken("cargo", function() described(name, c[4], key, "cargo failed") end)
		described(name, c[5], key, "both worked")
		local cargo = require "hummer_age_of_mobility::/features/ship_rework/cargo.lua"
		local old = cargo.FISH_ONLY
		cargo.FISH_ONLY = false
		local ok, err = pcall(described, name, c[6], key, "FISH_ONLY off")
		cargo.FISH_ONLY = old
		if not ok then error(err, 0) end
	end
	-- every sentence key has its parts, and only known parts
	local keys = {}
	for _, k in pairs(notes.KEYS) do keys[k] = true end
	for k in pairs(keys) do
		T.truthy(notes.NEEDS[k], k .. ": in NEEDS")
		for _, p in ipairs(notes.NEEDS[k]) do T.truthy(p == "stats" or p == "cargo", k .. ": " .. tostring(p)) end
	end
end)

T.test("notes: partsDone; a direct call without done adds the sentence, odd rows pass", function()
	local tora, wop = tbl.rowOf(file("tora_typ")), tbl.rowOf(file("wopper"))
	T.eq(notes.partsDone(tora, nil), true)
	T.eq(notes.partsDone(tora, { stats = false, cargo = true }), true)
	T.eq(notes.partsDone(tora, { stats = true, cargo = false }), false)
	T.eq(notes.partsDone(wop, { stats = false, cargo = true }), false)
	-- a table with neither field (a ctx by mistake) counts as no done
	T.eq(notes.partsDone(wop, {}), true)
	T.eq(notes.partsDone(wop, { log = {} }), true)
	T.eq(notes.partsDone(wop, { cargo = true }), false)
	T.eq(notes.partsDone(wop, "x"), true)
	-- no row or a ship not in the table: both needed (no sentence anyway)
	T.eq(notes.partsDone(nil, { stats = true, cargo = true }), true)
	T.eq(notes.partsDone(nil, { stats = true }), false)
	local d = ship("tora_typ")
	T.eq(#notes.apply(file("tora_typ"), d, tora, { stats = true, cargo = false }), 0)
	T.eq(d.metadata.description.description, VANILLA.tora_typ)
	T.eq(#notes.apply(file("tora_typ"), d, tora, { stats = false, cargo = true }), 1)
end)

------------------------------------------------------------------------
-- the 1966 event (event_text.lua, events.lua)
------------------------------------------------------------------------

local function ui(key) return "<" .. key .. ">" end

T.test("event: title, background, button, tooltip and credit from the approved draft, ja and en", function()
	local t = events.text("container")
	T.eq(t.title.ja, "The Box")
	T.eq(t.title.en, "The Box")
	T.eq(t.button.ja, "船は海の上でしか稼がない")
	T.eq(t.button.en, "A ship earns money only when she's at sea")
	T.eq(t.buttonTooltip.ja, "マルコム・マクリーンの言葉（C. W. Ebeling「Evolution of a Box」、Invention & Technology、2009年による）")
	T.eq(t.buttonTooltip.en, "Malcom McLean, as quoted in C. W. Ebeling, \"Evolution of a Box\", Invention & Technology, 2009")
	T.eq(t.artCredit.ja, "左：1946年、ロッテルダムで人手によるバナナの荷揚げ（Anefo / Nationaal Archief、CC0）。右：1966年、同じ港でコンテナの荷揚げ（Nederlandse Spoorwegen / Het Utrechts Archief、CC0）")
	T.eq(t.artCredit.en, "Left: unloading bananas by hand, Rotterdam, 1946 (Anefo / Nationaal Archief, CC0). Right: unloading containers in the same port, 1966 (Nederlandse Spoorwegen / Het Utrechts Archief, CC0)")
	T.truthy(t.background.ja:find("^1950年代の港の荷役は、"), "background ja")
	T.truthy(t.background.ja:find("書き換えるほどの影響を及ぼしました。$"), "background ja")
	T.truthy(t.background.en:find("^In the ports of the 1950s, "), "background en")
	T.truthy(t.background.en:find("redrew the very map of the world's industrial regions%.$"), "background en")
	T.eq(t.title.ja:find("仮", 1, true), nil)
	-- every field has its key for translators, ja and en
	local rs = events.runtimeStrings()
	for _, part in ipairs({ "title", "background", "game", "art_credit", "button", "button_tip" }) do
		local s = rs["event_container_" .. part]
		T.truthy(s and s.ja ~= "" and s.en ~= "", "event_container_" .. part)
	end
end)

T.test("event: the four game lines, the factor from the table", function()
	local t = events.text("container")
	for _, lang in ipairs({ "ja", "en" }) do
		T.eq(#t.game[lang], 4, lang)
		for i, l in ipairs(GAME[lang]) do T.eq(t.game[lang][i], sub(l, X), lang .. " " .. i) end
		local p = events.popup({ lang = lang, ui = ui, event = "container", text = t })
		local sys
		for _, s in ipairs(p.sections) do if s.key == "systems" then sys = s end end
		T.eq(#sys.lines, 4, lang .. ": the window shows the four")
	end
	-- another factor in the table: the lines follow it
	local old = tbl.YARD.loadSpeedModifier
	local before = package.loaded[EVENT_TEXT]
	package.loaded[EVENT_TEXT] = nil
	tbl.YARD.loadSpeedModifier = 5
	local ok, t5 = pcall(require, EVENT_TEXT)
	tbl.YARD.loadSpeedModifier = old
	package.loaded[EVENT_TEXT] = before
	T.truthy(ok, tostring(t5))
	T.eq(t5.game.ja[2], sub(GAME.ja[2], 5))
	T.eq(t5.game.en[2], sub(GAME.en[2], 5))
end)

T.test("event: the button's tooltip reaches the window, ja and en; none on a plain close", function()
	local t = events.text("container")
	for _, lang in ipairs({ "ja", "en" }) do
		local p = events.popup({ lang = lang, ui = ui, event = "container", text = t })
		T.eq(p.button, t.button[lang], lang)
		T.eq(p.buttonTip, t.buttonTooltip[lang], lang)
		T.eq(p.heading, "The Box", lang)
		-- the picture, and its credit under it
		T.eq(p.image, "hummer_age_of_mobility::/features/ship_rework/event_art.tga")
		T.eq(p.imageCredit, t.artCredit[lang], lang)
	end
	-- a text with a tooltip but no button of its own: the plain close, no tooltip
	local p = events.popup({ lang = "en", ui = ui, event = "container",
		text = { title = { ja = "a", en = "a" }, buttonTooltip = { ja = "b", en = "b" } } })
	T.eq(p.button, "<close>")
	T.eq(p.buttonTip, nil)
	-- the other events have no tooltip: none
	for _, ev in ipairs({ "strawberries", "super_express" }) do
		local q = events.popup({ lang = "en", ui = ui, event = ev })
		T.truthy(q, ev)
		T.eq(q.buttonTip, nil, ev)
	end
end)
