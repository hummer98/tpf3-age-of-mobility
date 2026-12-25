-- vehicle_emissions' PCC event (D-20261130-10): the game script keeps the
-- year in vehicle_emissions' slice, and the 1945 window
-- (aom_window/events.lua) opens from it once per save. Not before 1945, at
-- 1945 (and at once in a game started later, as the super express in a
-- game started after 1981), once across a save and a load, never while
-- vehicle_emissions is off; odd slices do not raise. {1} in the window's
-- game line and in the AoM window's row is the PCC exception's noise
-- factor (model.lua M.EXCEPTIONS), so a change of it changes both. The
-- texts are aom-text's (pcc_event_texts_20261130.md), checked here as they
-- are.
local T = ...

local ev = require "hummer_age_of_mobility::/features/vehicle_emissions/event.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_emissions/model.lua"
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"

local TEXT = "hummer_age_of_mobility::/features/vehicle_emissions/event_text.lua"

local function pccException()
	for _, e in ipairs(model.EXCEPTIONS) do if e.id == "pcc" then return e end end
end

local function world(y, modParams)
	local w = T.mock.world()
	w.year = y
	w.modParams = modParams or {}
	ev._resetForTests()
	return w
end

-- one update in a new worker, the game time moved past the look window
local function tick(w)
	w.gameTime = w.gameTime + ev.CHECK_EVERY_MS
	ev._resetForTests()
	T.gameScript({ T.feature("vehicle_emissions") }, w).update(nil, w.state, 1)
end

local function slice(w)
	return w.state.data and w.state.data.f and w.state.data.f.vehicle_emissions or nil
end

local function isOn(w)
	local opts = T.options({ T.feature("vehicle_emissions") }, w.modParams)
	-- true / false for a feature in the index (ctx.isOn), nil for one not in it
	return function(id) if opts[id] then return opts[id].enabled end end
end

local function peekOf(w)
	return function(id) return id == "vehicle_emissions" and slice(w) or nil end
end

-- the switch's index for "off" (the feature's enabled param, 1-based)
local OFF = { vehicle_emissions = 1 }

-- a text with its own {1} filled again from a factor (the text file read
-- again after model.lua's table changed)
local function reloadText()
	package.loaded[TEXT] = nil
	local t = require(TEXT)
	package.loaded[TEXT] = nil
	return t
end

T.test("events.lua: the pcc row, last in ORDER, the feature's slice, text and picture", function()
	T.eq(events.valid("pcc"), true)
	T.eq(events.ORDER[#events.ORDER], "pcc")
	local e = events.LIST.pcc
	T.eq(e.feature, "vehicle_emissions")
	T.eq(e.textPath, TEXT)
	T.eq(e.art, "hummer_age_of_mobility::/features/vehicle_emissions/event_art.tga")
	-- the picture in the mod: a TGA of 720 x 405, as the other events'
	local fh = assert(io.open(T.root .. "/content/features/vehicle_emissions/event_art.tga", "rb"))
	local h = fh:read(18)
	fh:close()
	T.eq(h:byte(3), 2, "uncompressed true colour")
	T.eq(h:byte(13) + h:byte(14) * 256, 720); T.eq(h:byte(15) + h:byte(16) * 256, 405)
	T.eq(h:byte(17), 24)
end)

T.test("introduced: 1945 and later; nil, empty and odd slices are false", function()
	T.eq(ev.YEAR, 1945)
	T.eq(ev.introduced({ year = 1944 }), false)
	T.eq(ev.introduced({ year = 1945 }), true)
	T.eq(ev.introduced({ year = 1990 }), true, "a game started later")
	T.eq(ev.introduced({ year = "1945" }), true, "a number read back as text")
	T.eq(ev.introduced(nil), false)
	T.eq(ev.introduced({}), false, "never looked")
	T.eq(ev.introduced({ warned = "europe>japan" }), false, "the region check's mark alone")
	T.eq(ev.introduced({ year = "x" }), false)
	T.eq(ev.introduced("1945"), false)
	T.eq(ev.introduced(T.mock.userdata({ 1945 })), false)
	local cyc = { year = 1950 }
	cyc.self = cyc
	T.eq(ev.introduced(cyc), true)
end)

T.test("game script: the year goes into the slice, written only when it changes, the region mark kept", function()
	local w = world(1944)
	tick(w)
	T.eq(slice(w).year, 1944)
	local sets = w.state.sets
	tick(w)
	T.eq(w.state.sets, sets, "the same year: nothing written")
	w.state.data.f.vehicle_emissions.warned = "europe>japan"
	w.year = 1945
	tick(w)
	T.eq(slice(w).year, 1945)
	T.eq(slice(w).warned, "europe>japan", "region_check's field kept")
end)

T.test("game script: no year yet writes nothing, and does not raise", function()
	local w = world(nil)
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true)
	api.engine.util.getYear = function() error("not loaded") end
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true)
end)

T.test("game script: within one worker the year is looked at once per CHECK_EVERY_MS", function()
	local w = world(1944)
	local script = T.gameScript({ T.feature("vehicle_emissions") }, w)
	w.gameTime = 10
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1944)
	w.year = 1945
	w.gameTime = 10 + ev.CHECK_EVERY_MS - 1
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1944, "too soon")
	w.gameTime = 10 + ev.CHECK_EVERY_MS
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1945)
	-- a load in the same Lua state turns the clock back: looked at again
	w.year = 1944
	w.gameTime = 5
	script.update(nil, w.state, 1)
	T.eq(slice(w).year, 1944)
end)

T.test("game script: an unreadable state is not written, and is read again at the next look", function()
	local w = world(1945)
	local get = w.state.get
	w.state.get = function() error("busy") end
	tick(w)
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true, "no year written")
	w.state.get = get
	tick(w)
	T.eq(slice(w).year, 1945)
end)

T.test("window: not up to 1944, due in 1945", function()
	local w = world(1900)
	tick(w)
	T.eq(events.due(isOn(w), peekOf(w)), nil, "1900")
	w.year = 1944
	tick(w)
	T.eq(events.due(isOn(w), peekOf(w)), nil, "1944")
	w.year = 1945
	tick(w)
	T.eq(events.due(isOn(w), peekOf(w)), "pcc", "1945")
end)

T.test("window: a game started after 1945 gets it at the first update, as the super express after 1981", function()
	local w = world(1990)
	T.eq(events.due(isOn(w), peekOf(w)), nil, "before the first update")
	tick(w)
	T.eq(events.due(isOn(w), peekOf(w)), "pcc")
	-- the super express in a game started after its year: due at once too
	local on = function(id) return id == "express_fare" or nil end
	T.eq(events.due(on, function() return { th = { year = 1990 } } end), "super_express")
end)

T.test("window: once; after a save and a load it does not open again", function()
	local w = world(1945)
	tick(w)
	T.eq(events.due(isOn(w), peekOf(w)), "pcc")
	-- shown in this GUI session, not closed yet
	T.eq(events.due(isOn(w), peekOf(w), nil, { pcc = true }), nil)
	-- closed: aom_window marks it in the save
	local seen = { pcc = true }
	T.eq(events.due(isOn(w), peekOf(w), seen), nil)
	local saved = w.state:get()
	local w2 = world(1946)
	w2.state.data = saved
	w2.gameTime = 0
	tick(w2)
	T.truthy(ev.introduced(slice(w2)), "the slice still says it has come")
	T.eq(events.due(isOn(w2), peekOf(w2), seen), nil, "marked in the save: not again")
	w2.year = 1990
	tick(w2)
	T.eq(events.due(isOn(w2), peekOf(w2), seen), nil, "later years: not again")
end)

T.test("window: vehicle_emissions off, no slice and no window, even in 1990", function()
	local w = world(1990, OFF)
	T.eq(isOn(w)("vehicle_emissions"), false, "the switch reads off")
	tick(w)
	tick(w)
	T.eq(slice(w) == nil or slice(w).year == nil, true, "the game script does not run")
	T.eq(events.due(isOn(w), peekOf(w)), nil)
	-- even with a slice that says 1945 has come, off means no window
	T.eq(events.due(isOn(w), function() return { year = 1990 } end), nil)
	T.eq(events.due(function() return nil end, function() return { year = 1990 } end), nil, "not in the index")
end)

T.test("window: nil, empty and odd slices do not raise and do not open it", function()
	local on = function(id) return id == "vehicle_emissions" or nil end
	T.eq(events.due(on, function() return nil end), nil)
	T.eq(events.due(on, function() return {} end), nil)
	T.eq(events.due(on, function() return { year = "x" } end), nil)
	T.eq(events.due(on, function() return T.mock.userdata({}) end), nil)
	T.eq(events.due(on, function() error("unreadable") end), nil)
	T.eq(events.due(on, function() return { year = 1945 } end, T.mock.userdata({}), "x"), "pcc")
end)

T.test("window: after the other events (ORDER), one at a time", function()
	local on = function() return true end
	local slices = { strawberries = { auto = { announced = true } }, express_fare = { th = { year = 1990 } },
		ship_rework = { year = 1990 }, vehicle_emissions = { year = 1990 } }
	local function peek(id) return slices[id] end
	T.eq(events.due(on, peek), "strawberries")
	T.eq(events.due(on, peek, { strawberries = true, super_express = true, container = true }), "pcc")
end)

-- The texts as aom-text approved them (pcc_event_texts_20261130.md), {1}
-- the factor; the document is the source, these lines the check.
local WANT = {
	title = { ja = "社長たちの電車", en = "The company presidents' streetcar" },
	game = {
		ja = "PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4 など）は、騒音が {1}倍になります。",
		en = "PCC-type trams (Pittsburgh PCC 1643, Toronto PCC A-7, Tatra T4 and others) are quieter, at {1} times the noise.",
	},
	button = { ja = "速く、静かに、なめらかに", en = "Fast, Quiet, Smooth" },
	buttonTooltip = {
		ja = "トロント交通委員会の1938年の冊子の表紙の言葉（トロント市公文書館）",
		en = "The cover of a Toronto Transportation Commission brochure, 1938 (City of Toronto Archives)",
	},
	artCredit = {
		ja = "1938年、ワシントンD.C.を走る流線形の路面電車（Harris & Ewing、米国議会図書館）、パブリックドメイン。切り抜き",
		en = "A streamlined streetcar in Washington, D.C., 1938 (Harris & Ewing, Library of Congress), public domain (cropped)",
	},
	cond = { ja = "PCC 型のトラム（ピッツバーグ鉄道 1643形・Toronto PCC A-7・タトラ T4）", en = "PCC-type trams (Pittsburgh PCC 1643, Toronto PCC A-7, Tatra T4)" },
	res = {
		ja = "騒音がさらに ×{1} になります",
		en = "Their noise is a further x{1}",
	},
}

T.test("text: the fields the window reads, ja and en, as approved; no de (as the other events)", function()
	local t = require(TEXT)
	for _, k in ipairs({ "title", "button", "buttonTooltip", "artCredit" }) do
		T.eq(t[k].ja, WANT[k].ja, k .. ".ja")
		T.eq(t[k].en, WANT[k].en, k .. ".en")
		T.eq(t[k].de, nil, k .. ".de")
	end
	T.truthy(t.background.ja:find("^1930年ごろ、北米の路面電車は苦境にありました。"), "background ja")
	T.truthy(t.background.ja:find("世界で最も多く造られた型の路面電車と言われています。$"), "background ja end")
	T.truthy(t.background.en:find("^Around 1930, North America's streetcars were in trouble%."), "background en")
	T.truthy(t.background.en:find("the \"PCC car\", named after", 1, true), "the quotes kept")
	T.truthy(t.background.en:find("the most%-built tram type in the world%.$"), "background en end")
	T.eq(#t.game.ja, 1); T.eq(#t.game.en, 1)
	T.truthy(#t.sources > 0, "sources kept for reference")
	local rs = events.runtimeStrings()
	T.eq(rs.event_pcc_title.ja, WANT.title.ja)
	T.eq(rs.event_pcc_button_tip.en, WANT.buttonTooltip.en)
	T.eq(rs.event_pcc_game.ja, t.game.ja[1])
end)

T.test("text: {1} is the PCC exception's noise factor from model.lua, and follows a change of it", function()
	local e = assert(pccException(), "model.lua has the pcc exception")
	T.eq(ev.noise(), e.mult.noise)
	local f = tostring(e.mult.noise)
	local t = require(TEXT)
	T.eq(t.game.ja[1], (WANT.game.ja:gsub("{1}", f)))
	T.eq(t.game.en[1], (WANT.game.en:gsub("{1}", f)))
	-- the window's data, ja and en
	for _, lang in ipairs({ "ja", "en" }) do
		local p = events.popup({ lang = lang, ui = function(k) return "<" .. k .. ">" end, event = "pcc" })
		T.eq(p.heading, WANT.title[lang], lang)
		T.eq(p.button, WANT.button[lang], lang)
		T.eq(p.buttonTip, WANT.buttonTooltip[lang], lang)
		T.eq(p.image, "hummer_age_of_mobility::/features/vehicle_emissions/event_art.tga")
		T.eq(p.imageCredit, WANT.artCredit[lang], lang)
		T.eq(p.sections[1].key, "background")
		T.eq(p.sections[2].key, "systems")
		T.eq(p.sections[2].lines[1], (WANT.game[lang]:gsub("{1}", f)), lang)
	end
	-- the table changed: the text read again says the new factor
	local keep = e.mult.noise
	e.mult.noise = 0.6
	local ok, err = pcall(function()
		T.eq(ev.noise(), 0.6)
		local t2 = reloadText()
		T.eq(t2.game.ja[1], (WANT.game.ja:gsub("{1}", "0.6")))
		T.eq(t2.game.en[1], (WANT.game.en:gsub("{1}", "0.6")))
	end)
	e.mult.noise = keep
	if not ok then error(err, 0) end
	-- no pcc exception, or an odd one: nil (the texts never raise)
	T.eq(ev.noise({}), nil)
	T.eq(ev.noise({ { id = "pcc", mult = { noise = { idle = 1 } } } }), nil)
	T.eq(ev.noise({ { id = "pcc" } }), nil)
	T.eq(ev.noise({ "x", { id = "pcc", mult = { noise = 0.5 } } }), 0.5)
	-- a factor per component (a table) cannot be one number: "?" in the
	-- window's line, not a line with the number left out
	e.mult.noise = { idle = 0.8, speed = 0.7, power = 0.7 }
	ok, err = pcall(function()
		T.eq(reloadText().game.ja[1], (WANT.game.ja:gsub("{1}", "?")))
	end)
	e.mult.noise = keep
	if not ok then error(err, 0) end
end)

-- the pollution tab's rows in order, with their key numbers (tabs.strings:
-- tab_pollution_r<n>_cond / _res, counted over every group)
local function pollutionRows()
	local out = {}
	for _, tab in ipairs(tabs.TABS) do
		if tab.key == "pollution" then
			for _, g in ipairs(tab.groups) do
				for _, r in ipairs(g.rows) do out[#out + 1] = r end
			end
		end
	end
	return out
end

T.test("tabs: the PCC row after the vehicles' other rows, its texts as approved, and its keys", function()
	local rows = pollutionRows()
	local at
	for i, r in ipairs(rows) do if r.cond.ja == WANT.cond.ja then at = i end end
	T.truthy(at, "the PCC row")
	T.eq(rows[at - 1].cond.ja, "バラ積みの貨車とダンプの粉じん", "right under the dust row")
	local r = rows[at]
	T.eq(r.cond.en, WANT.cond.en)
	T.eq(r.res.ja, WANT.res.ja); T.eq(r.res.en, WANT.res.en)
	T.eq(table.concat(r.needs, ","), "vehicle_emissions")
	T.eq(r.option, nil, "no setting: its {1} is the table's")
	local s = tabs.strings()
	T.eq(s["tab_pollution_r" .. at .. "_cond"].ja, WANT.cond.ja)
	T.eq(s["tab_pollution_r" .. at .. "_res"].en, WANT.res.en)
	-- the keys count the rows: the stations' row is the next
	T.eq(s["tab_pollution_r" .. (at + 1) .. "_cond"].ja, "駅・停留所・ターミナル")
	T.eq(s["tab_pollution_r" .. (at - 1) .. "_cond"].ja, "バラ積みの貨車とダンプの粉じん")
	-- strings.json has the keys as generated
	local fh = assert(io.open(T.root .. "/strings.json", "rb"))
	local js = fh:read("*a")
	fh:close()
	T.truthy(js:find("hummer_age_of_mobility_aom_window__s__tab_pollution_r" .. at .. "_cond", 1, true), "in strings.json")
end)

T.test("tabs: the window fills {1} with the factor, and follows a change of the table", function()
	local rows = pollutionRows()
	local at
	for i, r in ipairs(rows) do if r.cond.ja == WANT.cond.ja then at = i end end
	local tab
	for _, t in ipairs(tabs.TABS) do if t.key == "pollution" then tab = t end end
	local function render(lang)
		local input = {
			lang = lang,
			isOn = function() return true end,
			index = { vehicle_emissions = true },
			tr = function(_, _, t) return type(t) == "table" and (t[lang] or t.en) or t end,
		}
		local ok, blocks = pcall(view.ruleTab, input, function(k) return k end, tab, { vehicle_emissions = true })
		T.truthy(ok, tostring(blocks))
		local found
		local function walk(x)
			if type(x) ~= "table" then return end
			if x.kind == "rule" and type(x.cond) == "string" and x.cond == WANT.cond[lang] then found = x; return end
			for _, v in pairs(x) do walk(v) end
		end
		walk(blocks)
		return found
	end
	local e = assert(pccException())
	local f = tostring(e.mult.noise)
	for _, lang in ipairs({ "ja", "en" }) do
		local row = render(lang)
		T.truthy(row, "the row is shown (" .. lang .. ")")
		T.eq(row.res, (WANT.res[lang]:gsub("{1}", f)), lang)
	end
	T.eq(rows[at].values()[1], f)
	local keep = e.mult.noise
	e.mult.noise = 0.6
	local ok, err = pcall(function()
		T.eq(render("en").res, (WANT.res.en:gsub("{1}", "0.6")))
	end)
	e.mult.noise = keep
	if not ok then error(err, 0) end
end)
