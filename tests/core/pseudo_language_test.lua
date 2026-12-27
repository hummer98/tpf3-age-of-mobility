-- A made-up translation of everything: every text of the catalogue
-- (tools/locale.lua) with its letters put as full-width ones ("Ｏｎ"), and
-- base's own words and names marked the same way. What the player reads is
-- then built in that language: the settings, the AoM window's tabs, the era
-- popups, the events, the hints, the cards in the industry, vehicle, line
-- and town windows, the notifications. A plain English word anywhere is a
-- text no translation file can reach, so translating every key would still
-- leave it in English. The digits and "%" of the texts are marked too, so a
-- plain one is a figure the code wrote: in a language with a decimal comma
-- it must not be in the English way ("1.5", "110,520": core/number.lua).
local T = ...
local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local G = dofile(T.root .. "/tools/generate.lua")
local L = dofile(T.root .. "/tools/locale.lua")

local index = T.registry.loadIndex()
local byKey, order = G.checkLocales(index.list, {})
local FEATURES = "hummer_age_of_mobility::/features/"
local view = require(FEATURES .. "aom_window/view.lua")
local tabs = require(FEATURES .. "aom_window/tabs.lua")
local texts = require(FEATURES .. "era_and_region/texts.lua")
local region = require(FEATURES .. "era_and_region/region.lua")

------------------------------------------------------------------------
-- the marked texts
------------------------------------------------------------------------

-- the letters, digits and "%" of s as full-width ones, {n} left alone
local function mark(s)
	local parts = {}
	local function wide(x)
		return (x:gsub("[%w%%]", function(c)
			local cp = c:byte() + 0xFEE0
			return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
		end))
	end
	local at = 1
	for a, hole, b in s:gmatch("(){(%d)}()") do
		parts[#parts + 1] = wide(s:sub(at, a - 1)) .. "{" .. hole .. "}"
		at = b
	end
	return table.concat(parts) .. wide(s:sub(at))
end

-- the translation file of lang with every text of the catalogue it needs
local function marked(lang)
	local out = {}
	for _, k in ipairs(order) do
		local c = byKey[k]
		if not c.langs or c.langs[lang] then out[k] = { text = mark(c.en), src = l10n.hash(c.en) } end
	end
	return out
end

-- runs fn(tr) as a game in lang whose every text is marked. gameKnows:
-- whether the game's _ gives AoM's strings (the GUI) or not (the fallback
-- through core/text.lua)
local playing -- the language of the run
local function inLanguage(lang, gameKnows, fn)
	playing = lang
	local file = marked(lang)
	local savedTr, savedApp, savedFile = _G._, _G.app, package.loaded[l10n.modulePath(lang)]
	package.loaded[l10n.modulePath(lang)] = file
	l10n.reset()
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = lang } end } end }
	_G._ = function(k)
		if k:find("^" .. T.registry.STRING_PREFIX) then
			local c = byKey[k]
			return gameKnows and c and c.kind == "strings" and file[k].text or k
		end
		return mark(k) -- base's own words
	end
	local ok, err = pcall(fn, function(id, key, fallback) return text.get(id, key, fallback, lang) end)
	_G._, _G.app, package.loaded[l10n.modulePath(lang)] = savedTr, savedApp, savedFile
	l10n.reset()
	if not ok then error(err, 0) end
end

------------------------------------------------------------------------
-- what is left in English
------------------------------------------------------------------------

-- fields that are not text (ids, resources, classes)
local NOT_TEXT = { kind = true, key = true, id = true, path = true, image = true, class = true, region = true, icon = true, icons = true,
	under = true, needs = true, carrier = true, state = true, status = true, previewImage = true, which = true, field = true, t = true,
	soundOnMount = true, group = true, cls = true, balanceCls = true, perCls = true, resName = true, menuCategory = true, action = true,
	customAction = true, hudIcons = true, previewIcon = true, params = true, fold = true, event = true, hint = true, pending = true,
	-- the works a decade's text rests on, each under its own title
	sources = true }

-- the strings of t (nested) with a plain word: { "where: text" }
local function plain(t, where, out, seen)
	out, seen = out or {}, seen or {}
	if type(t) == "string" then
		if t:find("%a%a") then out[#out + 1] = where .. ": " .. t end
	elseif type(t) == "table" and not seen[t] then
		seen[t] = true
		for k, v in pairs(t) do
			if not NOT_TEXT[k] then plain(v, where .. "." .. tostring(k), out, seen) end
		end
	end
	return out
end

-- What is written in the English way in s for lang, or nil: a decimal
-- point, a comma before three digits (no figure of the mod has three
-- decimals), a % without the space lang puts before it, x for ×
local function englishFigure(s, lang)
	local m = number.MARKS[lang]
	if not m then return nil end
	-- lang's own groups taken out first ("1.234.567" -> "1234567")
	if m.group == "." then
		s = s:gsub("%d[%d%.]*", function(f)
			local rest, n = f:gsub("^%d%d?%d?", "", 1), 1
			while n > 0 and rest ~= "" do rest, n = rest:gsub("^%.%d%d%d", "", 1) end
			if rest == "" then return (f:gsub("%.", "")) end
		end)
	end
	return s:match("%d+%.%d+") or s:match("%d+,%d%d%d") or (m.percent ~= "%" and s:match("%d%%")) or s:match("%f[%w]x%d")
end

local function figures(t, where, out, seen)
	out, seen = out or {}, seen or {}
	if type(t) == "string" then
		if englishFigure(t, playing) then out[#out + 1] = where .. ": " .. t end
	elseif type(t) == "table" and not seen[t] then
		seen[t] = true
		for k, v in pairs(t) do
			if not NOT_TEXT[k] then figures(v, where .. "." .. tostring(k), out, seen) end
		end
	end
	return out
end

-- every string of t (nested)
local function strings(t, out)
	out = out or {}
	for _, v in pairs(t) do
		if type(v) == "string" then out[#out + 1] = v elseif type(v) == "table" then strings(v, out) end
	end
	return out
end

local function noneLeft(t, where)
	T.truthy(t ~= nil, where .. ": nothing built")
	local out = plain(t, where)
	T.eq(#out, 0, "left in English: " .. table.concat(out, "\n  "))
	local figs = figures(t, where)
	T.eq(#figs, 0, "a figure written the English way: " .. table.concat(figs, "\n  "))
end

-- the runs: a Latin-script language, Chinese (its own amounts, no spaces
-- between sentences) and Korean, each by the game's _ and by the fallback
local RUNS = { { "de", true }, { "de", false }, { "zh_CN", true }, { "zh_CN", false }, { "ko", false }, { "ru", false }, { "es", false } }
local function each(fn)
	for _, r in ipairs(RUNS) do inLanguage(r[1], r[2], function(tr) fn(tr, r[1]) end) end
end

------------------------------------------------------------------------
-- the window
------------------------------------------------------------------------

-- names the game or the player gives: Japanese letters here, so that they
-- are told from a text of the mod
local TOWN, LINE, CARGO, WORKS = "町", "線", "荷", "工"

local function statsSnapshot()
	local stats = require(FEATURES .. "aom_window/stats.lua")
	local ring = require "hummer_age_of_mobility::/core/bill_ring.lua"
	local function c(v)
		local t = {}
		for i = 1, 13 do t[i] = v end
		return t
	end
	local r
	for col = 7, 18 do
		for _, x in ipairs({ { "ROAD", "crew" }, { "RAIL", "crew" }, { "ROAD", "aging" }, { "RAIL", "subsidy", 90 }, { nil, "upgrades" } }) do
			r = ring.add(r, col, x[1], x[2], x[3] or -4e6)
		end
	end
	return stats.build({ nowCol = 19, ring = r, price = 2.345, wage = 3, crewYear = 60000, crewYearBy = { ROAD = 24000, TRAM = 42000 }, pastLife = 2,
		vehicles = { ROAD = 4, TRAM = 2, RAIL = 3, WATER = 1, AIR = 1 }, interest = -7,
		fin = { columns = 13, interest = c(-7), by = {
			ROAD = { income = c(1e3), vehicle = c(-30), vmaint = c(-10), street = c(-5) },
			RAIL = { income = c(2e7), vehicle = c(-8e5), track = c(-10) },
			WATER = { income = c(3e9), vehicle = c(-40) },
			AIR = { income = c(5e5), vehicle = c(-3) },
			OTHER = { maint_other = c(-4) },
		} },
		lines = {
			{ id = 1, name = LINE .. "1", carrier = "ROAD", vehicles = 2, all = 900, running = -100 },
			{ id = 2, name = LINE .. "2", carrier = "RAIL", vehicles = 1, all = 3e6 },
			{ id = 3, name = LINE .. "3", carrier = "WATER", vehicles = 1, all = -5e9 },
			{ id = 4, name = LINE .. "4", carrier = "AIR", vehicles = 1, all = 12 },
		} })
end

local function feature(id) return index.byId[id] end
-- everything on but the hidden features (registry.options: never on)
local function on(id) return not (feature(id) and feature(id).hidden) end

local function windowInput(tr, lang, over)
	local up = { pollution = require(FEATURES .. "industry_upgrades/pollution.lua"), boost = require(FEATURES .. "industry_upgrades/boost.lua"),
		groups = require(FEATURES .. "industry_upgrades/groups.lua") }
	local i = {
		lang = lang, tr = tr, year = 1985, isOn = on,
		featureName = function(id) return feature(id) and feature(id).name end,
		-- the settings as aom_window.lua optionLabel reads them: the default
		optionLabel = function(id, key)
			for _, p in ipairs(feature(id).params or {}) do
				if p.key == key then return text.pick(p.values[p.default or 1], lang, text.paramValueKey(id, key, p.default or 1)) end
			end
		end,
		era = { region = "europe", setting = "auto", recordedYear = 1900 },
		psx = { hist = { ["1"] = { o = { { 40, 80 } }, ot = "40,9000,4000,20000,12000,20,45000;" } } },
		aging = { last = { total = 9, aged = 2, bill = 1234567, year = 1984 } },
		prosperity = { towns = { ["1"] = { need = 6, have = 4, mult = 1.1 } } },
		inflation = { level = 3, price = 0.015, wage = 0.025 },
		unlock = { height = 12, next = { h = 13, ids = { "a", "b" } } }, unlockRules = require(FEATURES .. "industry_unlock/rules.lua"),
		express = { th = { limited = 94, express = 80, super = 150, year = 1985 } },
		towns = {
			{ id = 1, name = TOWN .. "1", level = 14, demands = 7, ratings = { pollution = 0.4, noise = 0.6, urban_care = 0.7, traffic_congestion = 0.8,
				people_happiness = 0.9, cargo_delivery = 1 } },
			{ id = 2, name = TOWN .. "2", level = 3, demands = 2, ratings = { pollution = 0.9 } },
		},
		ratingName = function(r) return _G._(r.base) end, nameOf = function(id) return TOWN .. tostring(id) end,
		models = { speed = require(FEATURES .. "passenger_speed_xp/model.lua"), exposure = require(FEATURES .. "exposure_pollution_rating/exposure.lua"),
			express = require(FEATURES .. "express_fare/model.lua") },
		upgradeSteps = { pollution = up.pollution.STEPS, boost = up.boost.STEPS, tables = up.pollution.TABLES, materials = up.boost.MATERIALS,
			material = up.boost.MATERIAL, industries = up.groups.INDUSTRIES },
		cargoInfo = function() return { name = CARGO, icon = "x.tga" } end, industryName = function() return WORKS end,
		freshCargo = { { id = 5, seconds = 1000, name = CARGO, town = true }, { id = 7, seconds = 1286, name = CARGO, town = false } },
		stats = statsSnapshot(), texts = texts, region = region, hintsOn = true, welcome = true, version = "1.2.3", build = "12345678",
	}
	for k, v in pairs(over or {}) do i[k] = v end
	return i
end

T.test("the AoM window: every tab, the statistics, the About page", function()
	each(function(tr, lang)
		for _, over in ipairs({
			{},
			{ year = 1902, unlock = { height = 0 }, stats = false, inflation = { price = 0, wage = 0, level = 1 }, aging = false, psx = false },
			{ year = 2031, unlock = { height = 40, allDone = true }, era = { region = "japan", setting = "japan", recordedYear = 2031 },
				express = { th = { limited = 94, express = 80 } } },
			{ year = 1950, isOn = function(id) if id == "aom_window" then return true end return false end, unlock = {}, towns = {} },
			{ year = false, era = false },
		}) do
			local input = windowInput(tr, lang, over)
			for k, v in pairs(over) do if v == false then input[k] = nil end end
			local snap = view.snapshot(input)
			-- the welcome, the rule tabs, the statistics
			T.eq(#snap.tabs, #tabs.TABS + 2, "tabs built")
			for _, tab in ipairs(snap.tabs) do noneLeft(tab, lang .. " " .. tostring(over.year) .. " tab " .. tab.key) end
			snap.tabs = nil
			-- (the mod's name and version, and the web addresses)
			for i = #snap.about.blocks, 1, -1 do
				if tostring(snap.about.blocks[i].res):find("^https?://") or tostring(snap.about.blocks[i].text):find("12345678", 1, true) then
					snap.about.blocks[i] = { snap.about.blocks[i].cond }
				end
			end
			noneLeft(snap, lang .. " window")
		end
	end)
end)

T.test("the AoM window: the values that are whole numbers in today's tables, with a fraction", function()
	each(function(tr, lang)
		local base = windowInput(tr, lang)
		local steps, models = {}, {}
		for k, v in pairs(base.upgradeSteps) do steps[k] = v end
		steps.boost = {}
		for i, s in ipairs(base.upgradeSteps.boost) do
			steps.boost[i] = setmetatable({ pollution = s.pollution + 0.25 }, { __index = s })
		end
		for k, v in pairs(base.models) do models[k] = v end
		models.exposure = setmetatable({ regionEraFactor = function() return 0.625 end }, { __index = base.models.exposure })
		models.speed = setmetatable({ TUNING = setmetatable({ ratioFull = 2.5 }, { __index = base.models.speed.TUNING }) }, { __index = base.models.speed })
		for _, era in ipairs({ base.era, false }) do
			local input = windowInput(tr, lang, { upgradeSteps = steps, models = models })
			input.era = era or nil
			local shown = {}
			for _, tab in ipairs(view.snapshot(input).tabs) do noneLeft(tab, lang .. " tab " .. tab.key); shown[#shown + 1] = table.concat(strings(tab), "\n") end
			shown = table.concat(shown, "\n")
			for _, v in ipairs({ number.short(62.5, 1, lang), number.write("2.5", lang), number.write("12.25", lang) }) do
				T.truthy(shown:find(v, 1, true), lang .. ": " .. v .. " shown")
			end
		end
	end)
end)

T.test("the era popups: every region and decade, with the sale ends made again from the models", function()
	local meta = require(FEATURES .. "aom_window/era_vehicle_models.lua")
	each(function(tr, lang)
		for _, r in ipairs({ "europe", "north_america", "japan" }) do
			local rows = 0
			for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
				for _, first in ipairs({ false, true }) do
					local input = windowInput(tr, lang, { era = { region = r, setting = "auto", recordedYear = first and d or 1900 }, decade = d,
						vehicleModels = { meta = meta, look = function() return true end } })
					local p = view.popup(input)
					noneLeft(p, lang .. " " .. r .. " " .. d)
					for _, s in ipairs(p.sections) do if s.key == "ended" then rows = rows + #s.rows end end
				end
			end
			T.truthy(rows > 100, "sale ends shown: " .. rows)
		end
	end)
end)

-- the line that stands when a name of a sale end is left out
T.test("a sale-end line made again with fewer names is in the language too", function()
	local names = require(FEATURES .. "aom_window/vehicle_names.lua")
	each(function(_, lang)
		local meta = { src = { year = 1950, ends = { { ja = "マック", en = "Mack", files = { "a" } }, { ja = "D 1/3", en = "D 1/3", files = { "b" } } } } }
		local out = view.vehicleLines({ "src" }, { "x" }, lang, { meta = meta, look = function(f) return f == "a", 1950 end })
		T.eq(#out, 1)
		noneLeft(out, lang)
		T.truthy(out[1]:find(mark("Mack"), 1, true), out[1])
		T.eq(names.pick(meta.src.ends[1], "ja"), "マック")
		T.eq(names.pick(meta.src.ends[1], "en"), "Mack")
	end)
end)

T.test("one-off events and rule hints", function()
	local events, hints = require(FEATURES .. "aom_window/events.lua"), require(FEATURES .. "aom_window/hints.lua")
	each(function(tr, lang)
		for _, ev in ipairs(events.ORDER) do
			noneLeft(events.popup({ event = ev, lang = lang, isOn = function() return true end,
				ui = function(k) return tr(view.ID, k, tabs.UI[k]) end }), lang .. " event " .. ev)
		end
		local extras = require(FEATURES .. "aom_window/extras.lua")
		for _, ev in ipairs(extras.ORDER) do
			local p = extras.popup({ event = ev, lang = lang, company = { marks = {} }, test = { model = "a" },
				ui = function(k) return tr(view.ID, k, tabs.UI[k]) end,
				-- (no text of the mod's own: the tier's name is the line
				-- window's, the others are the game's or the player's)
				tierName = function() return "" end, nameOf = function() return "" end, pictureOf = function() return "" end, dateText = function() return "" end })
			p.paper.form, p.paper.line = nil, nil -- the layout's word; the sample line's name
			noneLeft(p, lang .. " extra edition " .. ev)
		end
		local n = 0
		for _, key in ipairs(hints.ORDER) do
			n = n + 1
			local h = hints.popup(key, function(k, fb) return tr(view.ID, k, fb) end, false, lang)
			h.hint = nil -- its key
			noneLeft(h, lang .. " hint " .. key)
		end
		T.truthy(n > 0, "hints built")
	end)
end)

------------------------------------------------------------------------
-- the cards in the game's windows
------------------------------------------------------------------------

local function trOf(tr, id, strings)
	return function(k) return tr(id, k, (strings or feature(id).strings)[k]) end
end

T.test("the industry window: the upgrades' cards, the workers' row", function()
	local V = require(FEATURES .. "industry_upgrades/view.lua")
	local kinds, groups = require(FEATURES .. "industry_upgrades/kinds.lua"), require(FEATURES .. "industry_upgrades/groups.lua")
	local gauge = require(FEATURES .. "industry_upgrades/workers_gauge.lua")
	local need = { { name = CARGO, perYear = 1234 } }
	each(function(tr, lang)
		local t = trOf(tr, "industry_upgrades", V.STRINGS)
		-- (V.strings: the levels' names too)
		local all = V.strings()
		local function names(k) return tr("industry_upgrades", k, all[k] or V.STRINGS[k]) end
		local cards = 0
		local function build(d)
			d.construction, d.balance = 1, d.balance or 1e9
			local m = V.model(d, names, lang)
			cards = cards + #m.cards
			noneLeft(V.texts(m), lang .. " " .. tostring(d.sections and d.sections[1] and d.sections[1].kind))
			-- tooltips and buttons (kind, construction: ids)
			noneLeft(m, lang .. " upgrades")
		end
		for _, kind in ipairs(kinds.LIST) do
			for _, raw in ipairs({ false, true }) do
				local group = raw and groups.RAW or groups.A
				for step = 0, #kind.STEPS do
					for _, running in ipairs({ true, false }) do
						build({ status = "ok", group = group, raw = raw, factorsOn = running, noAutoExtend = true, balance = running and 1e9 or 0, sections = { {
							kind = kind.ID, status = "ok", step = step, any = raw, upkeep = 9210, needs = need,
							live = { running = running, effect = 1, missing = not running and step == 2, stocks = { { name = CARGO, count = 0, capacity = 100, lot = 3, perYear = 4 } } },
							workers = raw and { capacity = 30, visitors = running and 12 or 3, need = 15 } or nil,
							renew = step == 1 and { CARGO } or nil, bridge = raw and step == 3 or nil,
							locked = step < #kind.STEPS and step + 1 or nil,
							gate = { ok = running, have = 0.25, need = 1.5, last = step == #kind.STEPS, capacity = running and 40000 or nil, from = step == 2 and 1999 or nil },
							options = step < #kind.STEPS and { { step = step + 1, cost = 575598, upkeep = 1234, needs = need, any = raw, capacity = 40, open = running, have = 0.25,
								need = 1.5, unmade = not running and { CARGO } or nil, noCargo = step == 4 or nil, dropped = { CARGO } } } or {},
						} } })
					end
				end
				for _, status in ipairs({ "factors_off", "input_off" }) do build({ status = "ok", group = group, raw = raw, sections = { { kind = kind.ID, status = status, step = 1, options = {} } } }) end
			end
		end
		for _, status in ipairs({ "gone", "not_wrapped" }) do build({ status = status, sections = {} }) end
		build({ status = "ok", pending = { kind = "boost", step = 2 }, sections = { { kind = "boost", status = "ok", step = 1, live = {}, upkeep = 1,
			options = { { step = 2, cost = 5, upkeep = 1, needs = need } } } } })
		T.truthy(cards > 50, "cards built: " .. cards)
		noneLeft(gauge.tooltip({ arrived = 1, capacity = 2, free = 3, full = 4 }, t("workers_gauge_tip"), text.fill), lang .. " workers")
	end)
end)

T.test("the vehicle, line and town windows' cards", function()
	local fresh, prosperity = require(FEATURES .. "cargo_freshness/card.lua"), require(FEATURES .. "prosperity_xp/card.lua")
	local aging, express = require(FEATURES .. "vehicle_aging/model.lua"), require(FEATURES .. "express_fare/model.lua")
	each(function(tr, lang)
		for _, ageMs in ipairs({ 0, 100000, 700000, 990000, 1500000 }) do
			noneLeft(fresh.build({ tr = trOf(tr, "cargo_freshness", fresh.STRINGS), lang = lang, now = 2000000, fullAt = 0.5, fareMax = 1.3,
				cargos = { { name = CARGO, deadlineMs = 1000000, items = { { pickup = 2000000 - ageMs, ext = 0 } } } } }), lang .. " freshness")
		end
		for _, e in ipairs({ { level = 3 }, { level = 14 }, { level = 14, entry = { level = 14, need = 0 } },
			{ level = 14, entry = { level = 14, need = 6, have = 4, mult = 1.1, missing = { "a", "b" } } } }) do
			e.lang, e.tr, e.names, e.icons = lang, trOf(tr, "prosperity_xp", prosperity.STRINGS), function() return CARGO end, function() return "x.tga" end
			noneLeft(prosperity.build(e), lang .. " prosperity")
		end
		for _, age in ipairs({ 5, 50 }) do
			noneLeft(aging.vehicleView({ now = age * 1000, yMs = 1000, lang = lang,
				parts = { { purchase = 0, lifespan = 22500, powered = true }, { purchase = 0, lifespan = 20000, powered = false } } },
				trOf(tr, "vehicle_aging"), text.fill), lang .. " ageing")
		end
		local xtr = trOf(tr, "express_fare")
		local n = 0
		for _, th in ipairs({ express.thresholds(1950), express.thresholds(1995) }) do
			for _, super in ipairs({ true, false }) do
				for _, v in ipairs({ 20, 70, 85, 100, 160, false }) do
					for _, extra in ipairs({ {}, { eligible = false }, { eligible = false, why = "lightrail" }, { freight = true } }) do
						local info = { rec = v and { v = v, raw = v, at = 1, tier = express.tier(v, th) } or nil, th = th, eligible = true, superOk = super,
							est = { kmh = 90, source = "laps", used = 2 } }
						for k, x in pairs(extra) do info[k] = x end
						local card = express.lineView(info, xtr, text.fill, lang)
						noneLeft(card, lang .. " line")
						-- (none for a line of a kind that is not rated)
						local own = express.vehicleView({ kind = true, line = 5, lineName = LINE, view = card }, xtr, text.fill)
						if own or info.eligible then noneLeft(own, lang .. " vehicle's line") end
						n = n + 1
					end
				end
			end
		end
		noneLeft(express.vehicleView({ kind = true }, xtr, text.fill), lang .. " no line")
		T.truthy(n > 0)
	end)
end)

T.test("closing and attracting an industry: the card, the menu, the dialog, the tooltip", function()
	local panel, attract = require(FEATURES .. "industry_closure/panel.lua"), require(FEATURES .. "industry_closure/attract_tool.lua")
	-- builtin: a widget is its parameters
	local b = setmetatable({ type = setmetatable({}, { __index = function() return {} end }) }, { __index = function() return function(p) return p end end })
	each(function(tr, lang)
		local t = {}
		for k, v in pairs(feature("industry_closure").strings) do t[k] = tr("industry_closure", k, v) end
		for _, q in ipairs({ { ok = true, enough = true }, { ok = true, enough = false, shortText = "$5", upgrading = true }, { ok = false } }) do
			q.t, q.costText, q.name = t, "$1", WORKS
			for _, step in ipairs({ "none", "confirm", "sent" }) do noneLeft(panel.closure(b, q, { step = step }, {}), lang .. " closure") end
			T.truthy(panel.closureTitle(q))
		end
		local entry = { tag = "x", name = WORKS, ins = { { name = CARGO, id = 1 } }, outs = { { name = CARGO, id = 2 } } }
		noneLeft(attract.description(entry, t), lang .. " item")
		local reasons = { attract.unlockReason(entry, { x = CARGO }, t), attract.unlockReason(entry, { x = true }, t),
			attract.demandReason(entry, { demanded = {}, used = {} }, t) }
		T.eq(#reasons, 3)
		for _, q in ipairs({ { ok = true }, { ok = false, reasons = reasons }, { ok = false } }) do
			q.t, q.town, q.typeName, q.days, q.costText = t, TOWN, WORKS, { 1, 2 }, "$1"
			noneLeft(attract.dialog(q), lang .. " dialog")
			noneLeft(attract.lines(q, "hover"), lang .. " tooltip")
			noneLeft(attract.lines(q, "none"), lang .. " tooltip")
		end
	end)
end)

------------------------------------------------------------------------
-- the notifications, a ship's description, the settings
------------------------------------------------------------------------

T.test("the notifications", function()
	local function script(name) return require(FEATURES .. name .. "/notice.script.lua") end
	local era, closure, unlock, berries = script("era_and_region"), script("industry_closure"), script("industry_unlock"), script("strawberries")
	local restart = require "hummer_age_of_mobility::/core/restart_notice.script.lua"
	local savedApi = _G.api
	_G.api = { util = {}, res = { cargoTypeRep = { get = function() return { name = CARGO } end } } }
	local ok, err = pcall(each, function(_, lang)
		local function build(m, params, what)
			local r = m.build(params, lang)
			T.truthy(r and r.title ~= "" and r.description ~= "", what)
			noneLeft({ r.title, r.description }, lang .. " " .. what)
		end
		for _, r in ipairs({ "europe", "north_america", "japan" }) do
			for d = 1900, 2030, 10 do
				build(era, { kind = "era", region = r, decade = d, sensitivity = true, controls = true, boosts = true, cleanMaintenance = true, cleanDepot = true,
					express = true, expressFirst = true, inflation = 3 }, "era " .. r .. d)
			end
			build(era, { kind = "region", region = r }, "region")
			build(era, { kind = "change", from = r, to = "japan", year = 1950, years = 10 }, "change")
		end
		for reason in pairs({ none = 1, land = 1, map = 1, x = 1 }) do build(closure, { kind = "failed", reason = reason, town = TOWN, tag = WORKS, cost = 1234567 }, "failed") end
		build(closure, { kind = "built", town = TOWN, tag = WORKS }, "built")
		build(closure, { kind = "poor", short = 1234567 }, "poor")
		build(unlock, { cargo = CARGO, cargoId = 1, town = TOWN, level = 5, last = true }, "unlock")
		build(unlock, { cargo = CARGO, cargoId = 1 }, "unlock")
		for _, k in ipairs({ "born", "demand", "moved" }) do build(berries, { kind = k, near = TOWN, demand = TOWN }, "strawberries " .. k) end
		noneLeft(restart.build({ load = "1", core = "2" }, lang), lang .. " restart")
	end)
	_G.api = savedApi
	if not ok then error(err, 0) end
end)

T.test("a ship's added sentence; every setting's name, values and tooltip", function()
	local notes, tbl = require(FEATURES .. "ship_rework/notes.lua"), require(FEATURES .. "ship_rework/table.lua")
	each(function(_, lang)
		local n = 0
		for _, row in ipairs(tbl.SHIPS) do
			local s = notes.note(row)
			if s then noneLeft(s, lang .. " ship"); n = n + 1 end
		end
		T.truthy(n > 5, "ships with a sentence: " .. n)
	end)
	local sj = G.stringsJson(index.list, { de = marked("de") })
	local block = sj:match('\n\t"de": {\n(.-)\n\t}')
	local n = 0
	for k, v in block:gmatch('\n?\t\t"([^"]+)": (".-"),?\n') do
		n = n + 1
		noneLeft(v:gsub("\\n", " "), k)
	end
	T.truthy(n > 500, "settings and texts read: " .. n)
end)

------------------------------------------------------------------------
-- the test itself
------------------------------------------------------------------------

T.test("a text without a key is caught: a hint, a vehicle's name, a word in the code", function()
	inLanguage("de", false, function(tr)
		local function left(input) return table.concat(plain(view.snapshot(input), "w"), "\n") end
		-- a hint added past the catalogue
		local hints = tabs.TABS[1].hints
		hints[#hints + 1] = { ja = "新しい", en = "Brand new hint" }
		local ok, s = pcall(left, windowInput(tr, "de"))
		hints[#hints] = nil
		T.truthy(ok and s:find("Brand new hint", 1, true), tostring(s))
		T.eq(left(windowInput(tr, "de")):find("Brand new hint", 1, true), nil)
		-- a sale end whose name is not in the catalogue
		local rows = view.vehicleRows({ "k" }, { "x" }, "de", { meta = { k = { year = 1950, ends = { { ja = "車", en = "Unknown Car", files = {} } } } } })
		T.eq(#plain(rows, "rows"), 1)
		-- a word written in the code
		T.eq(#plain({ a = { text = "10 years" } }, "x"), 1)
		T.eq(#plain({ a = { text = mark("10 years, {1}") } }, "x"), 0)
	end)
end)

T.test("a figure in the English way is caught in a language with a decimal comma, its own way is not", function()
	for _, c in ipairs({ { "de", "12.8" }, { "de", "$110,520" }, { "de", "1.2345" }, { "de", "x0,75" }, { "ru", "1.234" }, { "ru", "2.88" },
		{ "es", "5%" }, { "es", "+2,5%" }, { "de", "5%" }, { "es", "1,234" } }) do
		T.truthy(englishFigure(c[2], c[1]), c[1] .. " " .. c[2])
	end
	for _, c in ipairs({ { "de", "12,8" }, { "de", "$110.520" }, { "de", "1.234.567" }, { "de", "2,28" }, { "de", "×0,75 5\194\160%" }, { "ru", "110\194\160520" },
		{ "es", "2,5\194\160%" }, { "ko", "1,234.5%" }, { "zh_CN", "x0.75" } }) do
		T.eq(englishFigure(c[2], c[1]), nil, c[1] .. " " .. c[2])
	end
end)

-- where the code reads a text without a key (no translation file is asked):
-- each place looked at, and why nothing English shows there
T.test("text.pick without a key, and a language compared by name: only the places known", function()
	local KNOWN = {
		-- base's own word is asked first (input.ratingName, base.mo has the
		-- six in every language); the table is for a game without it
		["aom_window/values_view.lua: text.pick(rating, input.lang)"] = true,
		-- without era_and_region's texts, which the window always hands in
		["aom_window/view.lua: text.pick(n, input.lang)"] = true,
	}
	local p = io.popen('cd "' .. T.root .. '/content" && grep -rnE "text\\.pick\\(|lang == .ja.|lang ~= .ja." features core --include=*.lua')
	local seen = 0
	for line in p:lines() do
		local file, code = line:match("^([^:]+):%d+:(.*)$")
		code = code:gsub("%-%-.*$", "")
		for call in code:gmatch("text%.pick(%b())") do
			local depth, commas = 0, 0
			for c in call:sub(2, -2):gmatch("[%(%),]") do
				if c == "(" then depth = depth + 1 elseif c == ")" then depth = depth - 1 elseif depth == 0 then commas = commas + 1 end
			end
			if commas < 2 then
				local name = file:gsub("^features/", "") .. ": text.pick" .. call
				T.truthy(KNOWN[name], "a text read without its key: " .. name)
				seen = seen + 1
			end
		end
		if code:find('lang [=~]= "ja"') then
			-- the bullet's head and the amounts' scale: marks and units, and
			-- the other languages have their own (text.bullet, stats.unitsOf)
			T.truthy(file == "core/text.lua" or file == "features/aom_window/stats.lua", "a language compared by name: " .. line)
		end
	end
	p:close()
	T.eq(seen, 2)
end)
