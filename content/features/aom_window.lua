-- The AoM window: a button in the game's mod button area (top left) opens
-- a window with the mod's rules in tabs (each with why it is so, each
-- feature with its state, and a few values of the running game) and the
-- decades so far as buttons. A decade's introduction is a popup of its own
-- (a different window, view.popup / ui.eraPopup). When era_and_region
-- records a new decade for the window (s.pending, its setting "notices"),
-- the popup opens by itself on that decade; closing it marks the decade
-- seen in this feature's slice, so a load does not open it twice.
-- The welcome page (the first tab, "Getting started") opens by itself once
-- per save: the game script decides once whether this save gets it (a new
-- game or a save AoM is added to: yes; a save AoM was in before: no,
-- view.welcomeDecision) and closing it marks it seen, the same way as a
-- decade. While it is due and not closed, a decade's introduction waits,
-- and opens after it.
-- A one-off event (aom_window/events.lua: strawberries' first coming,
-- D-20261118-17) opens in the era popup's window once per save, after the
-- welcome and after any decade due; closing it marks it seen in this
-- feature's slice (s.events), so a load does not open it twice.
-- A rule hint (aom_window/hints.lua, D-20261122-07) opens in a small window
-- of its own once per save and hint, after the welcome, the decade and the
-- one-off event, when the player's first depot of its kind stands (counted
-- here in gui.update); closing it marks it seen (s.hints). The save's
-- switch s.hintsOn starts as the mod setting "hints" (copied once by the
-- game script) and is turned by the welcome page's check or the hint's
-- "Don't show again".
--
-- Threads: the react side (aom_window/window.script.lua) calls no game
-- API in a render or step; it asks this GUI script through
-- fireGuiScriptEvent (gui.handleEvent, main thread), and this GUI script
-- tells it through api.gui.fireReactEvent from gui.update.
local registry = require "hummer_age_of_mobility::/core/registry.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
local live = require "hummer_age_of_mobility::/features/aom_window/live.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local state = require "hummer_age_of_mobility::/core/state.lua"
local fresh = require "hummer_age_of_mobility::/features/aom_window/fresh.lua"
local eraModels = require "hummer_age_of_mobility::/features/aom_window/era_models.lua"
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"
local events = require "hummer_age_of_mobility::/features/aom_window/events.lua"
local extras = require "hummer_age_of_mobility::/features/aom_window/extras.lua"
local papers = require "hummer_age_of_mobility::/features/expo/papers.lua"
local expoReadout = require "hummer_age_of_mobility::/features/expo/readout.lua"
local expoWorld = require "hummer_age_of_mobility::/features/expo/world.lua"
local hints = require "hummer_age_of_mobility::/features/aom_window/hints.lua"
local company = require "hummer_age_of_mobility::/features/aom_window/company.lua"
local companyWorld = require "hummer_age_of_mobility::/features/aom_window/company_world.lua"
local companyLook = require "hummer_age_of_mobility::/features/aom_window/company_look.lua"
local vehicleNames = require "hummer_age_of_mobility::/features/aom_window/vehicle_names.lua"
local stats = require "hummer_age_of_mobility::/features/aom_window/stats.lua"
local statsLive = require "hummer_age_of_mobility::/features/aom_window/stats_live.lua"
local statsView = require "hummer_age_of_mobility::/features/aom_window/stats_view.lua"
local valuesView = require "hummer_age_of_mobility::/features/aom_window/values_view.lua"
local valuesReadout = require "hummer_age_of_mobility::/features/aom_window/values_readout.lua"
-- core.VERSION / core.BUILD for the About page's version line
local core = require "hummer_age_of_mobility::/core/core.lua"

local F = {}

F.id = "aom_window"
F.name = { ja = "AoM ウィンドウ", en = "AoM window" }
F.description = {
	ja = table.concat({
		"画面の左上に AoM のボタンを追加します。",
		"ルールの説明、今のゲームでの値、統計、これまでの時代紹介を見られます。",
		"オフだと、時代紹介はバニラの通知で出ます。ルールのヒントは出ません。",
	}, "\n"),
	en = table.concat({
		"Adds an AoM button at the top left of the screen.",
		"It shows the rules, the values in this game, statistics and past era introductions.",
		"When off, era introductions come as vanilla notifications, and rule hints do not appear.",
	}, "\n"),
}
F.defaultEnabled = true

-- a new game's first hintsOn only (copied into the save once): a mod
-- setting cannot be changed in a running game, the welcome page's check
-- turns the save's own switch
F.params = {
	{
		key = "hints",
		name = { ja = hints.TEXTS.setting.ja, en = hints.TEXTS.setting.en },
		tooltip = { ja = hints.TEXTS.setting_tip.ja, en = hints.TEXTS.setting_tip.en },
		uiType = "Button",
		values = {
			{ value = true, ja = "オン", en = "On" },
			{ value = false, ja = "オフ", en = "Off" },
		},
		default = 1,
	},
}

F.strings = tabs.strings()
-- the rule hints' texts (aom_window/hints.lua M.TEXTS)
for k, t in pairs(hints.strings()) do F.strings[k] = t end
-- the About page's texts (aom_window/about.lua, through view.aboutStrings)
for k, t in pairs(view.aboutStrings()) do F.strings[k] = t end
-- the texts this window makes at run time (the sale-end rows, the one-off
-- events' windows), for the translation files
F.runtimeStrings = { ended_line = view.ENDED.line, ended_row = view.ENDED.row, chart_unit = view.CHART_UNIT }
for k, t in pairs(events.runtimeStrings()) do F.runtimeStrings[k] = t end
for k, t in pairs(extras.runtimeStrings()) do F.runtimeStrings[k] = t end
-- the names in the sale-end rows, vehicle ageing's numbers in the rules
for k, t in pairs(vehicleNames.runtimeStrings()) do F.runtimeStrings[k] = t end
for k, t in pairs(view.agingStrings()) do F.runtimeStrings[k] = t end

-- seconds between two looks of gui.update (it runs every frame) and
-- between two TICKs
local LOOK_SECONDS = 1
local TICK_SECONDS = 2
-- frames between looks when no clock can be read
local LOOK_FRAMES = 60

-- per GUI Lua state, only to skip work
-- per GUI Lua state, only to skip work: the look by the clock; by frames
-- (the first and every LOOK_FRAMES-th) without one
local look = clock.ticker(LOOK_SECONDS, LOOK_FRAMES, { firstFrame = true })
local lastTick = nil
-- game ms between two looks of the game script's update at the welcome
-- decision (each look copies this feature's slice); per worker, only to
-- skip work: a load makes the game time jump, which looks again
local DECIDE_EVERY_MS = 1000
local lastDecide = nil
-- the last state line written by the GUI (gui.update) and by the game
-- script: one line per load and per change, so a missing welcome page or
-- era popup can be told from the log (2026-11-16: the 1900s introduction
-- did not open and nothing in the log said why). Reset when the clock goes
-- back (a load in the same Lua state)
local lastGuiLine, lastGuiAt = nil, nil
local lastGameLine, lastGameAt = nil, nil
-- the react side has asked for a snapshot (the button or window is there)
local reactAsked = false
-- the statistics tab's reader failed (said once per GUI Lua state)
local statsFailSaid = false
-- The statistics tab's figures (stats_live.snapshot) as last built, and
-- the reader's version they were built at: built again only when the
-- reader read something (stats_live.version), not on every read of the
-- window (every 2 s); cleared when the tab is left or the window closed,
-- so a reopened tab shows no old month's figures, even read before its
-- open is told. statsFilter: the window's filter (EV_STATS),
-- for what the screen draws (stats_live.setShown). Per GUI Lua state.
local statsCache, statsVersion = nil, nil
local statsFilter = nil
local statsSnapSaid = false

local function stateLine(ctx, own, gui)
	local era = ctx.peek("era_and_region")
	local p = type(era) == "table" and type(era.pending) == "table" and tonumber(era.pending.decade) or nil
	local none = type(own) ~= "table"
	own = none and {} or own
	local w = none and "no game state" or own.welcome == nil and "undecided" or tostring(own.welcome)
	if gui and gui.welcome then w = w .. "/" .. tostring(gui.welcome) end
	return "welcome=" .. w ..
		" era pending=" .. (p and tostring(p) or "none") ..
		" seen=" .. tostring(own.seen or "none") ..
		(gui and (" shown=" .. tostring(gui.shown or "none")) or "") ..
		" region=" .. tostring(type(era) == "table" and era.region or "none") ..
		-- the events seen in the save, so a missing event window can be
		-- told from the log
		(type(own.events) == "table" and next(own.events) ~= nil and (" events seen=" .. (function()
			local k = {}
			for _, order in ipairs({ events.ORDER, extras.ORDER }) do
				for _, key in ipairs(order) do if own.events[key] then k[#k + 1] = key end end
			end
			for key in pairs(own.events) do if papers.valid(key) then k[#k + 1] = key end end
			return #k > 0 and table.concat(k, ",") or "?"
		end)()) or "")
end

local function fire(name, param)
	if not (api and api.gui and api.gui.fireReactEvent) then return false end
	return (pcall(api.gui.fireReactEvent, name, param))
end

local function year()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

local function model(path)
	local ok, m = pcall(require, path)
	return ok and type(m) == "table" and m or nil
end

local function featureName(id)
	local ok, f = pcall(require, registry.modulePath(id))
	return ok and type(f) == "table" and f.name or nil
end

-- The label of another feature's setting as the player chose it (the
-- default when the params cannot be read), in lang; nil for an unknown
-- feature or key. ctx.options holds this feature's settings only, so the
-- value is read as the core reads it (registry.options on the mod params).
-- Main thread only, like the rest of the snapshot.
-- the value behind it (nil when unknown), and the feature
local function optionValue(id, key)
	local ok, f = pcall(require, registry.modulePath(id))
	if not ok or type(f) ~= "table" then return nil end
	local okp, all = pcall(function() return api.engine.config.getModParams() end)
	local raw = okp and type(all) == "table" and all[registry.MOD_ID] or {}
	local okv, opts = pcall(registry.options, { f }, raw)
	local value = okv and opts[id] and opts[id][key]
	if value == nil then return nil end
	return value, f
end

local function optionLabel(id, key, lang)
	local value, f = optionValue(id, key)
	if value == nil then return nil end
	for _, p in ipairs(f.params or {}) do
		if p.key == key then
			for j, v in ipairs(p.values or {}) do
				-- (strings.json's key of the value: a translation file has it)
				if v.value == value then return text.pick(v, lang, text.paramValueKey(id, key, j)) end
			end
		end
	end
	return tostring(value)
end

-- base's own name of a rating in the player's language; nil (the
-- fallback table) when _ is missing or hands back the English key for a
-- Japanese player (a mod's GUI script that does not see base's catalogue)
local function ratingName(r, lang)
	local tr = _
	-- not a type check: in a Lua state where the game itself defines _ it
	-- may be a callable engine value whose type() is not "function" (as
	-- api's calls are); false (base/init.lua) or nil is none. Called in pcall
	if tr then
		local ok, s = pcall(tr, r.base)
		-- (any language but English: the English key handed back means base's
		-- catalogue was not seen)
		if ok and type(s) == "string" and s ~= "" and not (lang ~= "en" and s == r.base) then return s end
	end
	return nil
end

-- reading every town on the main thread: one line when a read takes
-- longer than this (ms, core/perf.lua's clock: the GUI's clock stays the
-- same all frame), to see the cost on a big map
local SLOW_READ_MS = 30

-- The decade era_and_region recorded for the window and the save has not
-- marked seen; withGui: also not yet shown in this GUI session (the one to
-- open the window on)
local function due(ctx, withGui)
	local era = ctx.peek("era_and_region")
	local own = ctx.gameState and ctx.gameState:get() or nil
	local shown = withGui and ctx.guiState:get().shown or nil
	return view.showDue(era and era.pending, own and own.seen, shown)
end

-- a window opened once per save: a one-off event's, an extra edition's or a
-- big event's paper (expo/papers.lua)
local function eventKey(key) return (events.valid(key) or extras.valid(key) or papers.valid(key)) and key or nil end

-- the big events' saved state while they are on
local function expoOf(ctx) return ctx.isOn("expo") == true and ctx.peek("expo") or nil end

-- the company's table as the GUI reads it from the save
local function companyOf(ctx)
	local own = ctx.gameState and ctx.gameState:get() or nil
	return company.clean(type(own) == "table" and own.company or nil)
end

-- The one-off event (events.lua) due and not marked seen in the save, or
-- after them the extra edition (extras.lua), then a big event's paper;
-- withGui: also not yet shown in this GUI session
local function eventDue(ctx, withGui)
	local own = ctx.gameState and ctx.gameState:get() or nil
	local shown = withGui and ctx.guiState:get().events or nil
	local seen = type(own) == "table" and own.events or nil
	return events.due(ctx.isOn, ctx.peek, seen, shown) or extras.due(companyOf(ctx), ctx.isOn("express_fare") == true, seen, shown)
		or papers.due(expoOf(ctx), seen, shown)
end

-- whether a one-off event or an extra edition has come in this game, seen
-- or not (s: the slice, in the game script). One that has not must not be
-- marked by a test: it would never open
local function eventCome(ctx, s, key)
	for _, k in ipairs(events.past(ctx.isOn, ctx.peek)) do if k == key then return true end end
	for _, e in ipairs(company.editions(company.clean(s.company), ctx.isOn("express_fare") == true)) do
		if extras.MARK[key] == e.key then return true end
	end
	return papers.come(expoOf(ctx), key)
end

-- reading the player's depots on the main thread: one line when a read
-- takes longer than this (ms, core/perf.lua's clock), to see the cost on
-- a big map
local SLOW_DEPOTS_MS = 10

-- Which of keys (hints with a "depot" trigger) have a depot of the player
-- standing: { [key] = true }. The list first (getEntitiesWithComponent,
-- as base's line manager lists the player's depots), each depot read
-- after it: no engine call inside a walk (engine.lua entitiesWith). The
-- depots are read again only when the list (its ids, sorted) changed
-- since the last read, or the hints looked for (g.depotKey, g: the GUI
-- state; hintDue drops it when the hints looked for change):
-- a player who never builds a shipyard would else have every depot read
-- each second. Not their number: a road depot pulled down and a rail one
-- built keep it. Main thread only (gui.update).
local function depotsFound(ctx, keys, g)
	local out = {}
	local t0 = perf.now()
	local ok, list = pcall(function()
		return api.engine.getEntitiesWithComponent(api.type.ComponentType.VEHICLE_DEPOT,
			{ requireOwnedByPlayer = api.engine.util.getPlayer() })
	end)
	if not ok then
		-- once per GUI session (its state: a load starts again), so a hint
		-- that never comes can be told from the log
		if not g.depotsSaid then
			g.depotsSaid = true
			ctx.guiState:set(g)
			ctx.log.warn("rule hints: the player's depots could not be listed: " .. tostring(list))
		end
		return out
	end
	local okE, enum = pcall(function() return api.type.enum.TransportMode end)
	if not okE or enum == nil then return out end
	local CT = api.type.ComponentType
	local ids = engine.vec(list)
	local sorted = {}
	for i, e in ipairs(ids) do sorted[i] = tostring(e) end
	table.sort(sorted)
	-- (the hints looked for changing drops the key: hintDue's depotNeed)
	local key = table.concat(sorted, ",")
	if g.depotKey == key then return out end
	g.depotKey = key
	ctx.guiState:set(g)
	local left = #keys
	for _, e in ipairs(ids) do
		local d = engine.getComp(e, CT.VEHICLE_DEPOT)
		for _, k in ipairs(keys) do
			if not out[k] and hints.depotIs(k, d, enum) then
				out[k] = true
				left = left - 1
			end
		end
		if left <= 0 then break end
	end
	local t1 = t0 and perf.now() or nil
	-- one line per GUI session at most
	if t1 and not g.depotsSlowSaid and ctx.log.over("depots read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_DEPOTS_MS, #ids .. " depots") then
		g.depotsSlowSaid = true
		ctx.guiState:set(g)
	end
	return out
end

-- The rule hint due (hints.lua), or nil: the save's switch on, not seen
-- in the save nor shown in this GUI session, its feature on, and its
-- trigger met. (The SHOW goes in the same look even when this look wrote
-- the GUI state: core/state.lua's flush keeps the shown mark the react
-- side writes inside fireReactEvent.) The depots are counted only for
-- the hints still to come and not found yet (found: kept in the GUI
-- state, so a hint waiting behind another window does not count them
-- again); with every hint seen or the switch off, nothing is counted.
local function hintDue(ctx)
	local own = ctx.gameState and ctx.gameState:get() or nil
	if type(own) ~= "table" then return nil end
	local g = ctx.guiState:get()
	local needed = hints.needed(ctx.isOn, own.hintsOn, own.hints, g.hints)
	-- the hints looked for changed (the switch turned, a hint seen): the
	-- last read's key goes, so the depots are read afresh
	local set = table.concat(needed, ",")
	if g.depotNeed ~= set then
		g.depotNeed, g.depotKey = set, nil
		ctx.guiState:set(g)
	end
	if #needed == 0 then return nil end
	local found = type(g.hintFound) == "table" and g.hintFound or {}
	local look = {}
	for _, k in ipairs(needed) do
		if not found[k] and hints.LIST[k].trigger == "depot" then look[#look + 1] = k end
	end
	if #look > 0 then
		local hit = depotsFound(ctx, look, g)
		if next(hit) ~= nil then
			for k in pairs(hit) do found[k] = true end
			g.hintFound = found
			ctx.guiState:set(g)
		end
	end
	return hints.due(needed, found)
end

-- the save's switch as the welcome page's check shows it: the game
-- script's copy, the mod setting until it has made one
local function hintsOn(ctx)
	local own = ctx.gameState and ctx.gameState:get() or nil
	if type(own) == "table" and type(own.hintsOn) == "boolean" then return own.hintsOn end
	return not (type(ctx.options) == "table" and ctx.options.hints == false)
end

-- The welcome page in the GUI: "show" (open the window on it), "open"
-- (shown in this GUI session, not closed yet), "undecided" (the game script
-- has not decided for this save yet), nil (not due: skipped, seen, or
-- closed in this session). A decade waits unless this is nil.
-- GUI looks (about 1 s each) a decade waits for an undecided welcome: the
-- decision normally comes within a second, but a game script that cannot
-- decide (unreadable state, no year, paused before its first update) must
-- not hold the era introductions back for good
local UNDECIDED_LOOKS = 10

local function welcome(ctx)
	local own = ctx.gameState and ctx.gameState:get() or nil
	if type(own) ~= "table" or own.welcome == nil then
		-- counted in the GUI state: a load starts the wait again
		if (tonumber(ctx.guiState:get().undecidedLooks) or 0) >= UNDECIDED_LOOKS then return nil end
		return "undecided"
	end
	if own.welcome ~= "due" then return nil end
	local g = ctx.guiState:get().welcome
	if g == "closed" then return nil end
	if g == "shown" then return "open" end
	return "show"
end

-- transit_subsidy's setting factor (nil when it is not in the index)
local function subsidyMult(ctx)
	local o = ctx.optionsOf and ctx.optionsOf("transit_subsidy") or nil
	return type(o) == "table" and tonumber(o.mult) or nil
end

-- the game's models for the popup's new-vehicle lines (view.vehicleLines;
-- era_models.current keeps them once they could be checked)
local function eraVehicleModels(ctx)
	local okR, rep = pcall(function() return api.res.modelRep end)
	return eraModels.current(okR and rep or nil,
		function() return model("hummer_age_of_mobility::/features/aom_window/era_vehicle_models.lua") end, ctx.log)
end

-- vanilla's inflation setting as the price and wage indices read it
-- (price_index.currentRates, which never raises: unreadable params give
-- the normal rates with level nil), for the economy tab and the first era
-- introduction
-- the attraction's wait in days and its next attraction's years in this
-- game's calendar, as its dialog counts them (view.attractNumbers); nil
-- when unreadable (the rows then give the default calendar's)
local function attractNumbers()
	local ok, a = pcall(function()
		local job = require "hummer_age_of_mobility::/features/industry_closure/job.lua"
		local pace = require "hummer_age_of_mobility::/features/industry_closure/pace.lua"
		local world = require "hummer_age_of_mobility::/features/industry_closure/world.lua"
		local spans, day = world.calendarSpans(), job.dayMs()
		return { days = { job.shownDays(job.WAIT_DAYS[1], day, spans), job.shownDays(job.WAIT_DAYS[2], day, spans) },
			years = spans and spans.year and spans.year > 0 and pace.CAP_MS / spans.year or nil }
	end)
	return ok and a or nil
end

local function inflation()
	local ok, r = pcall(priceIndex.currentRates)
	return ok and r or nil
end

-- industry_upgrades' levels for the AoM window's tables (view.stepTables)
local function upgradeSteps()
	local pm = model("hummer_age_of_mobility::/features/industry_upgrades/pollution.lua") or {}
	local bm = model("hummer_age_of_mobility::/features/industry_upgrades/boost.lua") or {}
	local gm = model("hummer_age_of_mobility::/features/industry_upgrades/groups.lua") or {}
	return { pollution = pm.STEPS, boost = bm.STEPS, tables = pm.TABLES, materials = bm.MATERIALS, material = bm.MATERIAL,
		industries = gm.INDUSTRIES }
end

-- a base industry's name in the game's language, by the stem of its
-- construction file ("steel_mill": ::/industries/steel_mill/steel_mill.con);
-- nil when it cannot be read (another build, a renamed file). Kept per GUI
-- Lua state: the names do not change while the game runs
local industryNames = {}
local function industryName(stem)
	if type(stem) ~= "string" then return nil end
	local hit = industryNames[stem]
	if hit ~= nil then return hit or nil end
	local ok, name = pcall(function()
		local rep = api.res.constructionRep
		local id = rep.find("::/industries/" .. stem .. "/" .. stem .. ".con")
		if not id or id < 0 then return nil end
		local d = rep.get(id)
		return d and d.description and d.description.name or nil
	end)
	local v = ok and type(name) == "string" and name ~= "" and name or nil
	industryNames[stem] = v or false
	return v
end

-- This game's perishable cargo (cargo_freshness's threshold: a deadline of
-- MAX_DEADLINE_SECONDS or less), shortest deadline first, each with whether
-- towns can demand it at all (its category has a land use in the
-- economy; false when the economy says none or does not list it). Read
-- once per GUI Lua state; nil when the cargo types cannot be read.
-- (the reading and the cache: aom_window/fresh.lua)
local function freshCargo()
	local fm = model("hummer_age_of_mobility::/features/cargo_freshness/model.lua")
	if not fm then return nil end
	return fresh.current(function()
		local cats = nil
		pcall(function()
			cats = api.res.economyRep.get(api.res.economyRep.find(api.res.getBaseConfig().economyId)).cargoCategories
		end)
		return api.res.cargoTypeRep, cats
	end, fm.isTarget)
end

-- the era popup of param.decade (view.popup); main thread only
local function popup(ctx, param)
	local lang = text.language()
	return view.popup({
		lang = lang,
		tr = function(id, key, fallback) return text.get(id, key, fallback, lang) end,
		isOn = ctx.isOn,
		era = ctx.peek("era_and_region"),
		texts = model("hummer_age_of_mobility::/features/era_and_region/texts.lua"),
		region = model("hummer_age_of_mobility::/features/era_and_region/region.lua"),
		vehicleModels = eraVehicleModels(ctx),
		decade = param.decade,
		-- transit_subsidy's factor: its era line shows the shares it pays
		subsidyMult = subsidyMult(ctx),
		inflation = inflation(),
		-- marked seen in the save when the popup closes; only once the
		-- welcome is out of the way (closing the welcome must not mark a
		-- decade that was never shown)
		pending = welcome(ctx) == nil and due(ctx, false) or nil,
	})
end

-- what an extra edition's names are made of
local function extraWords(lang)
	return {
		lang = lang,
		ui = function(key) return text.get(view.ID, key, tabs.UI[key], lang) end,
		-- the tiers as the line window names them
		tierName = function(tier)
			local f = model(registry.modulePath("express_fare"))
			local key = "line_tier_" .. tier
			return text.get("express_fare", key, f and f.strings[key], lang)
		end,
		nameOf = companyWorld.nameOf, pictureOf = companyWorld.pictureOf, dateText = companyWorld.dateText,
	}
end

-- an extra edition's window (extras.popup, the era popup's shape)
local function extraPopup(ctx, param)
	local input = extraWords(text.language())
	input.event, input.company, input.font = param.event, companyOf(ctx), live.fontSize()
	if param.test then
		local t = type(param.view) == "table" and param.view or {}
		input.test = { model = type(t.model) == "string" and t.model or companyWorld.someModel(), noPicture = t.picture == false, sample = t.sample == true,
				vehicle = type(t.vehicle) == "string" and t.vehicle or nil, line = type(t.line) == "string" and t.line or nil }
	elseif not param.again then
		input.pending = welcome(ctx) == nil and eventDue(ctx, false) or nil
	end
	return extras.popup(input)
end

-- a big event's paper (expo/papers.lua popup, the era popup's shape)
local function expoPopup(ctx, param)
	local lang = text.language()
	local test = param.test and (type(param.view) == "table" and type(param.view.values) == "table" and param.view.values or {}) or nil
	return papers.popup({
		lang = lang, event = param.event, slice = expoOf(ctx), live = expoReadout.live, dateText = companyWorld.dateText, test = test,
		title = text.get(view.ID, "extra_title", tabs.UI.extra_title, lang),
		pending = not test and welcome(ctx) == nil and eventDue(ctx, false) or nil,
	})
end

-- a one-off event's window (events.popup, the era popup's shape)
local function eventPopup(ctx, param)
	if extras.valid(param.event) then return extraPopup(ctx, param) end
	if papers.valid(param.event) then return expoPopup(ctx, param) end
	local lang = text.language()
	return events.popup({
		lang = lang,
		ui = function(key) return text.get(view.ID, key, tabs.UI[key], lang) end,
		event = param.event,
		isOn = ctx.isOn,
		-- marked seen in the save when the window closes; only once the
		-- welcome is out of the way, as a decade; never for the test
		-- event's window (dev_tests: it marks nothing)
		-- (nor for one opened again by its button)
		pending = not param.test and not param.again and welcome(ctx) == nil and eventDue(ctx, false) or nil,
	})
end

-- everything the window shows (view.snapshot); main thread only
local windowSnapshot
local function snapshot(ctx, param)
	if type(param) == "table" and hints.valid(param.hint) then
		local lang = text.language()
		return hints.popup(param.hint, function(key, fallback) return text.get(view.ID, key, fallback, lang) end, param.test == true, lang)
	end
	if type(param) == "table" and param.popup and eventKey(param.event) then return eventPopup(ctx, param) end
	if type(param) == "table" and param.popup then return popup(ctx, param) end
	local snap = windowSnapshot(ctx, type(param) == "table" and type(param.record) == "table" and param.record or nil)
	-- what the statistics tab draws, for the readout (stats_live.shown),
	-- while it is on screen
	if statsLive.isOpen() then
		for _, t in ipairs(snap.tabs or {}) do
			if t.key == view.STATS_TAB and t.stats then
				statsLive.setShown(statsView.shown(t.stats, statsFilter), clock.now())
			end
		end
	end
	-- the graph, the industry unlock and the town table of this snapshot,
	-- for the readout
	valuesReadout.setShown(valuesView.shown(snap), clock.now())
	return snap
end

-- the AoM window's snapshot (view.snapshot); main thread only. record: a
-- test view's names on the company's top speed (extras.records' test)
windowSnapshot = function(ctx, record)
	local w = welcome(ctx)
	local lang = text.language()
	local function tr(id, key, fallback) return text.get(id, key, fallback, lang) end
	local t0 = perf.now()
	local towns, fresh = live.rows()
	local t1 = t0 and perf.now() or nil
	if fresh and t1 then
		ctx.log.over("towns read ms", math.floor((t1 - t0) / 100 + 0.5) / 10, SLOW_READ_MS, #towns .. " towns")
	end
	local own, tiersOn, words = companyOf(ctx), ctx.isOn("express_fare") == true, extraWords(lang)
	words.font, words.test = live.fontSize(), record
	local expo, gameNow = expoOf(ctx), engine.gameTime()
	return view.snapshot({
		lang = lang,
		tr = tr,
		isOn = ctx.isOn,
		featureName = featureName,
		optionLabel = function(id, key) return optionLabel(id, key, lang) end,
		optionValue = function(id, key) return (optionValue(id, key)) end,
		year = year(),
		era = ctx.peek("era_and_region"),
		psx = ctx.peek("passenger_speed_xp"),
		inflation = inflation(),
		attract = ctx.isOn("industry_closure") ~= nil and attractNumbers() or nil,
		prosperity = ctx.peek("prosperity_xp"),
		-- industry_unlock's pyramid (values_view.unlock): its record and rules
		unlock = ctx.isOn("industry_unlock") == true and ctx.peek("industry_unlock") or nil,
		unlockRules = ctx.isOn("industry_unlock") == true and model("hummer_age_of_mobility::/features/industry_unlock/rules.lua") or nil,
		towns = towns,
		font = live.fontSize(),
		ratingName = function(r) return ratingName(r, lang) end,
		models = {
			speed = ctx.isOn("passenger_speed_xp") ~= nil and model("hummer_age_of_mobility::/features/passenger_speed_xp/model.lua") or nil,
			-- this year's sensitivity (view.values), read with the
			-- feature's own table (no subsidy share: D-20261126-21)
			exposure = ctx.isOn("exposure_pollution_rating") ~= nil and model("hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua") or nil,
			-- express_fare's thresholds by decade (view.lua's table under the
			-- express fare rules, D-20261201-12)
			express = ctx.isOn("express_fare") ~= nil and model("hummer_age_of_mobility::/features/express_fare/model.lua") or nil,
		},
		-- the cargo tables and chips: industry_upgrades' levels (its own
		-- STEPS), the cargo types' names and icons, this game's perishables
		-- (D-20261120-26: the tables by group, pollution control's two cargo
		-- tables, the boost's building materials, the industries' groups)
		upgradeSteps = ctx.isOn("industry_upgrades") ~= nil and upgradeSteps() or nil,
		industryName = industryName,
		cargoInfo = engine.cargoInfo,
		freshCargo = ctx.isOn("cargo_freshness") ~= nil and freshCargo() or nil,
		-- express_fare's last monthly rating, its thresholds (s.th)
		express = ctx.peek("express_fare"),
		-- the statistics tab's figures (nil before the reader's first)
		stats = statsCache,
		-- the company's records over them
		records = extras.records(own, tiersOn, words),
		-- the era tab's buttons that open a window again
		again = { events = events.buttons(ctx.isOn, ctx.peek, lang), extras = extras.buttons(own, tiersOn, words) },
		heritage = ctx.isOn("heritage_train") == true and ctx.peek("heritage_train") or nil,
		-- the big events: the offer, the hall, the visitors so far
		expo = expo and papers.rows(expo, expoReadout.live, gameNow and expoWorld.month(gameNow) or nil, lang) or nil,
		texts = model("hummer_age_of_mobility::/features/era_and_region/texts.lua"),
		region = model("hummer_age_of_mobility::/features/era_and_region/region.lua"),
		welcome = w == "show" or w == "open",
		-- the welcome page's check (the rule hints' switch)
		hintsOn = hintsOn(ctx),
		-- read on every snapshot (each time the window asks), not kept
		version = core.VERSION,
		build = core.BUILD,
	})
end

-- The marks of a close (EV_SEEN: the welcome, a decade, a one-off event,
-- a rule hint); also the test event seen_test's way, so it marks exactly
-- as closing would. Returns whether param named anything to mark and the
-- state could be written.
local function recordSeen(ctx, param)
	local d = tonumber(param.decade)
	local w = param.welcome == true
	local ev = eventKey(param.event)
	local hint = hints.valid(param.hint) and param.hint or nil
	if not d and not w and not ev and not hint then return false end
	local s = ctx.state:get()
	-- nothing set here would be written; the next close sends it again
	if ctx.state:broken() then return false end
	local changed = false
	if d and not (tonumber(s.seen) and tonumber(s.seen) >= d) then
		s.seen = d
		changed = true
	end
	if w and s.welcome ~= "seen" then
		s.welcome = "seen"
		changed = true
	end
	-- the welcome and decade line below only when one of them changed
	local told = changed
	if ev and not (type(s.events) == "table" and s.events[ev]) then
		s.events = type(s.events) == "table" and s.events or {}
		s.events[ev] = true
		changed = true
		ctx.log.info("event " .. ev .. " seen recorded" ..
			(type(param.via) == "string" and (" (closed by its " .. param.via:sub(1, 16) .. ")") or ""))
	end
	-- a rule hint closed; "Don't show again" (hintsOff) turns the switch off
	if hint then
		if not (type(s.hints) == "table" and s.hints[hint]) then
			s.hints = type(s.hints) == "table" and s.hints or {}
			s.hints[hint] = true
			changed = true
			ctx.log.info("rule hint " .. hint .. " seen recorded" ..
				(type(param.via) == "string" and (" (closed by its " .. param.via:sub(1, 16) .. ")") or ""))
		end
		if param.hintsOff == true and s.hintsOn ~= false then
			s.hintsOn = false
			changed = true
			ctx.log.info("rule hints off (the hint's \"Don't show again\")")
		end
	end
	if changed then ctx.state:set(s) end
	if told then
		ctx.log.info("seen recorded: " .. (w and "welcome page" or "") .. (w and d and ", " or "") ..
			(d and ("decade " .. tostring(d)) or "") .. " (seen=" .. tostring(s.seen or "none") ..
			-- how it was closed (window.script.lua markSeen), to tell a
			-- player's close from the game's in the log
			(type(param.via) == "string" and (", closed by its " .. param.via:sub(1, 16)) or "") .. ")")
	end
	return true
end

-- one line for a milestone decided: six a game at most
local function sayMilestone(ctx, c, key)
	local mark = c.marks[key]
	ctx.log.info(string.format("milestone %s: %.1f km/h on %s-%s-%s, %s, line %s", key, mark.kmh, tostring(mark.y), tostring(mark.m),
		tostring(mark.d), tostring(mark.name), tostring(mark.line)))
end

-- The company's top speed (company_look.lua), at every update: the fastest
-- moment of a run lasts no longer. The state is written only when a record,
-- a run or a milestone changed, and every few seconds for the reading's
-- own figures.
-- lookWritten: this worker's last look was saved. The write comes at the
-- end of that update, so its time is told at the next one
local lookWritten = false
local function lookAtTrains(ctx, now)
	if lookWritten then
		lookWritten = false
		companyLook.wrote(state.writeUs)
	end
	local s = nil
	local c, keys = companyLook.look(now, function()
		s = ctx.state:get()
		if ctx.state:broken() then return nil end
		return company.clean(s.company)
	end)
	if not c then return end
	s.company = c
	ctx.state:set(s)
	lookWritten, state.timeWrite, state.writeUs = true, true, nil
	for _, key in ipairs(keys) do sayMilestone(ctx, c, key) end
end

-- The month's ratings (express_fare's slice.news) taken into the company's
-- milestones and its highest average running speed, once a month
local function takeRatings(ctx, s, now)
	if ctx.isOn("express_fare") ~= true or ctx.state:broken() then return end
	local month = companyWorld.month(now)
	if month == nil or type(s.company) == "table" and s.company.rated == month then return end
	local x = ctx.peek("express_fare")
	local c = company.clean(s.company)
	local key, changed = company.rate(c, type(x) == "table" and x.news or nil)
	if not changed then return end
	s.company = c
	ctx.state:set(s)
	if key then sayMilestone(ctx, c, key) end
end

F.gameScript = {
	-- EV_SEEN comes from the window as a command; READ and SHOWN are GUI
	-- events (fireGuiScriptEvent), which reach guiHandleEvent only when the
	-- name is subscribed on the engine side (Dashboard Export, rev 26)
	-- EV_HINTS (the welcome page's check) and the two hint test events
	-- (relayed by the AoM button, dev_tests) come as commands too
	-- EV_STATS (the statistics tab on screen or not) is a GUI event as READ
	events = { view.EV_SEEN, view.EV_READ, view.EV_SHOWN, view.EV_HINTS, view.EV_HINT_RESET, view.EV_HINTS_SET, view.EV_SEEN_TEST, view.EV_STATS, view.EV_LOOK_RESET },
	stateVersion = 1,
	-- seen: the newest decade the popup has shown by itself and was closed on
	-- welcome: nil (not decided yet), "due", "seen" (closed), "skip" (a save
	-- AoM was in before); a field added to version 1, so no migration
	-- events: { [event key] = true } for the one-off events closed
	-- and the extra editions (events.lua, extras.lua) and the big events'
	-- papers (expo/papers.lua), also added to version 1
	-- hintsOn: the rule hints' switch (the mod setting "hints" copied by
	-- the first update, then the player's), hints: { [hint key] = true } for
	-- the rule hints closed (hints.lua); added to version 1 as well: a new
	-- version would wipe every seen mark
	-- company: the records and milestones (aom_window/company.lua), also
	-- added to version 1
	init = function(_ctx)
		return {}
	end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		lookAtTrains(ctx, now)
		if now ~= nil and lastDecide ~= nil and now >= lastDecide and now - lastDecide < DECIDE_EVERY_MS then return end
		lastDecide = now
		local s = ctx.state:get()
		if now ~= nil and lastGameAt ~= nil and now < lastGameAt then lastGameLine = nil end
		lastGameAt = now
		local line = stateLine(ctx, s, nil)
		if line ~= lastGameLine then
			lastGameLine = line
			ctx.log.info("game state " .. line)
		end
		takeRatings(ctx, s, now)
		-- the rule hints' switch starts as the mod setting, copied once: a
		-- later change of the setting does not turn the save's own switch
		if s.hintsOn == nil and not ctx.state:broken() then
			s.hintsOn = ctx.options.hints ~= false
			ctx.state:set(s)
			ctx.log.info("rule hints " .. (s.hintsOn and "on" or "off") .. " (the mod setting, copied into the save)")
		end
		if s.welcome ~= nil then return end
		-- an unreadable state looks like a new game: nothing would be written
		if ctx.state:broken() then return end
		local era = ctx.peek("era_and_region")
		local y = year()
		local d = view.welcomeDecision(s, era, y)
		if not d then return end
		s.welcome = d
		ctx.state:set(s)
		ctx.log.info("welcome page " .. (d == "due" and "due (new game or AoM new to this save)" or
			("skipped (AoM was in this save: " .. (s.seen and ("decade " .. tostring(s.seen) .. " seen") or
				("region recorded " .. tostring(era and era.recordedYear) .. ", now " .. tostring(y))) .. ")")))
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if type(param) ~= "table" then return nil end
		if name == view.EV_HINTS or name == view.EV_HINTS_SET or name == view.EV_HINT_RESET then
			-- the test events only with the development test tools on (the
			-- AoM button checked too)
			if name ~= view.EV_HINTS and not devTests.on(ctx) then return nil end
			local s = ctx.state:get()
			-- nothing set here would be written
			if ctx.state:broken() then return nil end
			if name == view.EV_HINT_RESET then
				local key = param.hint
				if key ~= "all" and not hints.valid(key) then return nil end
				if type(s.hints) == "table" then
					if key == "all" then s.hints = nil else s.hints[key] = nil end
					ctx.state:set(s)
				end
				ctx.log.info("rule hint " .. key .. " seen mark cleared (test)")
				return nil
			end
			local via = name == view.EV_HINTS and " (the welcome page's check)" or " (test)"
			-- one line for every switch event, taken or not, so a test can
			-- tell from the log what reached the game script
			if type(param.on) ~= "boolean" then
				ctx.log.info("rule hints switch ignored" .. via .. ": on is " .. type(param.on))
				return nil
			end
			if s.hintsOn ~= param.on then
				s.hintsOn = param.on
				ctx.state:set(s)
				ctx.log.info("rule hints " .. (param.on and "on" or "off") .. via)
			else
				ctx.log.info("rule hints already " .. (param.on and "on" or "off") .. via)
			end
			return nil
		end
		if name == view.EV_LOOK_RESET then
			if not devTests.on(ctx) then return nil end
			local s = ctx.state:get()
			if ctx.state:broken() then return nil end
			s.company = company.clean(s.company)
			companyLook.zero(s.company, engine.gameTime() or 0)
			ctx.state:set(s)
			ctx.log.info("company records: reading times set to zero (test)")
			return nil
		end
		if name == view.EV_SEEN_TEST then
			if not devTests.on(ctx) then return nil end
			local d = nil
			if param.era == true then
				local era = ctx.peek("era_and_region")
				d = type(era) == "table" and type(era.pending) == "table" and tonumber(era.pending.decade) or nil
				local y = year()
				if not d and y then d = math.floor(y / 10) * 10 end
			end
			local p = { decade = d, welcome = param.welcome == true or nil, hint = hints.valid(param.hint) and param.hint or nil, via = "test" }
			local ev = eventKey(param.event)
			if ev and not ctx.state:broken() then
				if eventCome(ctx, ctx.state:get(), ev) then
					p.event = ev
				else
					ctx.log.info("seen_test: event " .. ev .. " has not come in this game, not marked")
				end
			end
			if not recordSeen(ctx, p) then return nil end
			local parts = {}
			if p.welcome then parts[#parts + 1] = "welcome" end
			if d then parts[#parts + 1] = "era " .. tostring(d) end
			if p.event then parts[#parts + 1] = "event " .. p.event end
			if p.hint then parts[#parts + 1] = "hint " .. p.hint end
			ctx.log.info("seen_test: " .. table.concat(parts, ", ") .. " recorded")
			return nil
		end
		if name ~= view.EV_SEEN then return nil end
		recordSeen(ctx, param)
		return nil
	end,
}

F.gui = {
	update = function(ctx)
		-- the statistics tab's reader, every frame while the tab is open
		-- (its lines a few a frame: aom_window/stats_live.lua); nothing
		-- while it is closed. A failure must not keep the window's own
		-- look below from running.
		if statsLive.isOpen() then
			local src = statsLive.ctxSource(ctx)
			local okS, errS = pcall(statsLive.step, src, ctx.log)
			if not okS and not statsFailSaid then
				statsFailSaid = true
				ctx.log.warn("statistics: reading failed: " .. tostring(errS))
			end
			-- new figures: the tab's snapshot built once, and the window told
			-- to read it (the next read draws them)
			local v = statsLive.version()
			if v ~= statsVersion then
				statsVersion = v
				local okB, snapOrErr = pcall(statsLive.snapshot, src)
				if okB then
					statsCache = snapOrErr
				elseif not statsSnapSaid then
					statsSnapSaid = true
					ctx.log.warn("statistics: the figures could not be built: " .. tostring(snapOrErr))
				end
				if statsCache ~= nil then fire(view.EV_STATS_READY, {}) end
			end
		end
		local looked, now = look()
		if not looked then return end
		if now and lastGuiAt and now < lastGuiAt then lastGuiLine, reactAsked = nil, false end
		lastGuiAt = now
		local line = "GUI up (react " .. (reactAsked and "has read: button or window there" or "silent so far") .. "), " ..
			stateLine(ctx, ctx.gameState and ctx.gameState:get() or nil, ctx.guiState:get())
		if line ~= lastGuiLine then
			lastGuiLine = line
			ctx.log.info(line)
		end
		if not now or not lastTick or now < lastTick or now - lastTick >= TICK_SECONDS then
			lastTick = now
			-- the game script's dev_tests switch (its record in the saved
			-- state), which the react side cannot read itself; left out
			-- while it cannot be told
			fire(view.EV_TICK, { devTests = devTests.gameOn(ctx) })
		end
		-- SHOW again on every look until the react side answers "shown":
		-- a SHOW fired before the button was there is not lost. The welcome
		-- first; a decade waits until it is closed (or not due)
		local w = welcome(ctx)
		if w == "show" then fire(view.EV_SHOW, { welcome = true }) end
		if w == "undecided" then
			local g = ctx.guiState:get()
			g.undecidedLooks = (tonumber(g.undecidedLooks) or 0) + 1
			ctx.guiState:set(g)
		end
		if w ~= nil then return end
		local d = due(ctx, true)
		if d then
			fire(view.EV_SHOW, { decade = d })
			return
		end
		-- a one-off event after the decade (one popup window at a time: the
		-- react side holds it while another popup is open)
		local ev = eventDue(ctx, true)
		if ev then
			fire(view.EV_SHOW, { event = ev })
			return
		end
		-- a rule hint last (the react side holds it while another popup is
		-- open, and holds the decades and events while it is)
		local h = hintDue(ctx)
		if h then fire(view.EV_SHOW, { hint = h }) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name == view.EV_READ then
			reactAsked = true
			return snapshot(ctx, param)
		elseif name == view.EV_STATS then
			-- the window shows the statistics tab or no longer does (its tab,
			-- the window closed); the filter chosen. Leaving drops the last
			-- figures: the reader reads afresh when it opens again
			local open = type(param) == "table" and param.open == true
			if not open then statsCache, statsVersion = nil, nil end
			statsLive.setOpen(open)
			statsFilter = type(param) == "table" and type(param.filter) == "string" and param.filter or nil
			return { open = statsLive.isOpen() }
		elseif name == view.EV_SHOWN then
			-- the welcome: "shown" (stop SHOW), then "closed" (the decades go on)
			local wv = type(param) == "table" and param.welcome or nil
			if wv == "shown" or wv == "closed" then
				local g = ctx.guiState:get()
				if g.welcome ~= "closed" and g.welcome ~= wv then
					g.welcome = wv
					ctx.guiState:set(g)
					ctx.log.info("welcome page " .. wv .. " (GUI)")
				end
				return { welcome = g.welcome }
			end
			-- a rule hint: shown in this GUI session (no more SHOW for it)
			local hk = type(param) == "table" and hints.valid(param.hint) and param.hint or nil
			if hk then
				local g = ctx.guiState:get()
				g.hints = type(g.hints) == "table" and g.hints or {}
				if not g.hints[hk] then
					g.hints[hk] = true
					ctx.guiState:set(g)
					ctx.log.info("rule hint " .. hk .. " shown (GUI)")
				end
				return { hint = hk }
			end
			-- the test event hint_reset: this session's shown marks go too,
			-- so the hint can come again without a load
			local hr = type(param) == "table" and param.hintReset or nil
			if hr ~= nil then
				if not devTests.on(ctx) or not (hr == "all" or hints.valid(hr)) then return nil end
				local g = ctx.guiState:get()
				if type(g.hints) == "table" then
					if hr == "all" then g.hints = nil else g.hints[hr] = nil end
					ctx.guiState:set(g)
				end
				return { hintReset = hr }
			end
			local ev = type(param) == "table" and eventKey(param.event) or nil
			if ev then
				local g = ctx.guiState:get()
				g.events = type(g.events) == "table" and g.events or {}
				if not g.events[ev] then
					g.events[ev] = true
					ctx.guiState:set(g)
					ctx.log.info("event " .. ev .. " shown (GUI)")
				end
				return { event = ev }
			end
			local d = type(param) == "table" and tonumber(param.decade) or nil
			if not d then return nil end
			local g = ctx.guiState:get()
			if not tonumber(g.shown) or tonumber(g.shown) < d then
				g.shown = d
				ctx.guiState:set(g)
				ctx.log.info("era introduction " .. tostring(d) .. " shown (GUI)")
			end
			return { shown = d }
		end
		return nil
	end,
}

return F
