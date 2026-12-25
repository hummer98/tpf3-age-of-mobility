-- prospecting_off: vanilla's prospecting out of the build menu and the rank
-- rewards (decision D-20261119-07), and what saves of the retired
-- prospection_cooldown still hold
local T = ...

local f = T.feature("prospecting_off")
local explorations = require "hummer_age_of_mobility::/features/prospecting_off/explorations.lua"

local TYPE = "company_exploration"
local DIR = "::/game_mechanics/company/explorations/"

-- vanilla's explorations as base build 40444 has them (the fields the menu
-- reads): one with its own rank, one on the farm key
local function coal()
	return { cargoType = "::/cargos/coal/coal.cargo", icon = "game_mechanics/company/explorations/exploration_coal.tga",
		lockedIcon = "game_mechanics/company/explorations/exploration_coal_locked.tga", rankAndPermits = { { 6, 1 } },
		requiredTags = { "OUTPUT_COAL" }, menuCategory = { categories = { { category = "prospections", order = 7000 } } } }
end
local function grain()
	return { cargoType = "::/cargos/grain/grain.cargo", permitKey = "::/game_mechanics/company/permitKeys/permit_key_farm.res",
		requiredTags = { "OUTPUT_GRAIN" }, menuCategory = { categories = { { category = "prospections", order = 4000 } } } }
end

local RESOURCES = { "clay", "coal", "crude_oil", "fish", "grain", "iron_ore", "logs", "rubber", "sand", "stone", "vegetables", "wool" }

-- the rep with base's 12 explorations (as coal's, grain and vegetables as
-- grain's), a permit key and a game script config that must stay as they are
local function installRep(w, extra)
	local entries = {}
	for _, r in ipairs(RESOURCES) do
		local d = (r == "grain" or r == "vegetables") and grain() or coal()
		d.requiredTags = { "OUTPUT_" .. r:upper() }
		entries[#entries + 1] = { DIR .. "exploration_" .. r .. ".res", d, TYPE }
	end
	entries[#entries + 1] = { "::/game_mechanics/company/permitKeys/marketing.res", { name = "Marketing", rankAndPermits = { { 4, 1 } } }, "company_permit_key" }
	entries[#entries + 1] = { "::/game_mechanics/company/company_growth_config.res", { ticketPriceMultiplierAtMaxLevel = 0.5 } }
	for _, e in ipairs(extra or {}) do entries[#entries + 1] = e end
	return w.genericRep(entries, { idBase = 10 })
end

-- base's rule for a prospection item (construction_react_util
-- getPerksProspectionDefinitions: requiredTags not empty). The same
-- definitions make the build menu and the rank rewards
-- (getAllCompanyDefinitions takes every one with company metadata, which
-- each prospection item carries), so one count stands for both lists.
local function menuItems(rep)
	local n = 0
	local ids = rep.getAllOfType(TYPE)
	local i = 1
	while true do
		local ok, id = pcall(function() return ids[i] end)
		if not ok or id == nil then break end
		local d = rep.get(id).data
		if d.requiredTags ~= nil and next(d.requiredTags) ~= nil then n = n + 1 end
		i = i + 1
	end
	return n
end

local function run(raw, features)
	local fs = features or { f }
	return T.dispatch.runPostRun(fs, T.options(fs, raw or {}))
end

T.test("options: on by default, no settings besides the switch", function()
	T.eq(T.options({ f }, {}).prospecting_off.enabled, true)
	T.eq(f.params, nil)
	T.eq(f.gameScript, nil, "nothing in the save")
end)

T.test("hide: requiredTags emptied, the menu entry gone, the rest kept, the input untouched", function()
	local d0 = coal()
	local d, had = explorations.hide(d0)
	T.eq(had, true)
	T.eq(next(d.requiredTags), nil); T.eq(d.menuCategory, nil)
	T.eq(d.cargoType, "::/cargos/coal/coal.cargo"); T.eq(d.rankAndPermits[1][1], 6)
	T.eq(d0.requiredTags[1], "OUTPUT_COAL", "input not changed"); T.truthy(d0.menuCategory ~= nil)
	T.eq(explorations.listed(d0), true); T.eq(explorations.listed(d), false)
	-- a second run, or another mod that hid it: nothing to drop
	local d2, had2 = explorations.hide(d)
	T.eq(had2, false); T.eq(next(d2.requiredTags), nil)
	-- edge cases: no tags, empty data, odd data, a cycle
	T.eq(select(2, explorations.hide({ requiredTags = {} })), false)
	T.eq(select(2, explorations.hide({})), false)
	T.eq(select(2, explorations.hide({ requiredTags = "OUTPUT_COAL" })), false)
	T.eq(explorations.hide(nil), nil); T.eq(explorations.hide(42), nil); T.eq(explorations.hide("x"), nil)
	T.eq(explorations.hide(T.mock.userdata({ 1 })), nil, "userdata is not data to copy")
	T.eq(explorations.listed(nil), false)
	local cyc = coal(); cyc.self = cyc
	local dc, hc = explorations.hide(cyc)
	T.eq(hc, true); T.eq(dc.self, cyc, "shallow: a cycle is copied as a reference")
end)

T.test("postRunFn: none of the 12 prospections left for the build menu and the rank rewards; others untouched", function()
	local w = T.mock.world()
	local rep = installRep(w)
	T.eq(menuItems(rep), 12, "vanilla: 12 items")
	local ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(menuItems(rep), 0)
	for _, r in ipairs(RESOURCES) do
		local d = rep.written[DIR .. "exploration_" .. r .. ".res"]
		T.truthy(d, r); T.eq(d.menuCategory, nil, r); T.truthy(d.cargoType:find(r == "vegetables" and "grain" or "", 1, true), r)
	end
	T.eq(rep.written["::/game_mechanics/company/permitKeys/marketing.res"], nil)
	T.eq(rep.written["::/game_mechanics/company/company_growth_config.res"], nil)
	T.eq(w.logsWith("prospecting_off: 12 of 12 prospections taken out of the build menu and the rank rewards"), 1)
	-- a second load (another Lua state): nothing more to take out, no error
	run()
	T.eq(menuItems(rep), 0)
	T.eq(w.logsWith("prospecting_off: 0 of 12 prospections"), 1)
end)

T.test("postRunFn: another mod's exploration goes too (no prospecting at all)", function()
	local w = T.mock.world()
	local rep = installRep(w, { { "othermod::/explorations/exploration_gold.res", { cargoType = "othermod::/gold.cargo", requiredTags = { "OUTPUT_GOLD" } }, TYPE } })
	run()
	T.eq(menuItems(rep), 0)
	T.eq(w.logsWith("13 of 13 prospections"), 1)
end)

T.test("off: vanilla's prospecting stays", function()
	local w = T.mock.world()
	local rep = installRep(w)
	run({ prospecting_off = 1 })
	T.eq(rep.sets, 0)
	T.eq(menuItems(rep), 12)
end)

T.test("postRunFn: no rep, an unlistable rep, unreadable or unwritable entries: warned, no error", function()
	local w = T.mock.world()
	_G.api.res.genericRep = nil
	local _, failed = run()
	T.eq(#failed, 0); T.eq(w.logsWith("api.res.genericRep missing, prospecting left as vanilla's"), 1)
	w = T.mock.world()
	local rep = installRep(w)
	rep.getAllOfType = function() error("no list") end
	_, failed = run()
	T.eq(#failed, 0); T.eq(w.logsWith("explorations not listed"), 1)
	w = T.mock.world()
	rep = installRep(w)
	local realGet = rep.get
	rep.get = function(id)
		if id == 11 then error("unreadable") end
		local r = realGet(id)
		if id == 12 then r.setData = function() error("read only") end end
		if id == 13 then r.data = nil end
		return r
	end
	_, failed = run()
	T.eq(#failed, 0)
	T.eq(w.logsWith("exploration 11 unreadable, left as it is"), 1)
	T.eq(w.logsWith("exploration 13 unreadable, left as it is"), 1)
	T.eq(w.logsWith("exploration 12 not written: "), 1)
	T.eq(w.logsWith("9 of 12 prospections"), 1)
end)

T.test("no feature wraps vanilla's company script any more (prospections under way run vanilla's own postUpdate)", function()
	local w = T.mock.world()
	local fs = T.registry.loadIndex().list
	T.dispatch.installModifiers(fs, T.options(fs, {}), addModifier)
	local gs = { postUpdateScript = { fileName = "::/game_mechanics/company/company.script@postUpdate" } }
	local out = w.applyModifiers("loadGameScript", "::/game_mechanics/company/company.gs.lua", gs)
	T.eq(out.postUpdateScript.fileName, "::/game_mechanics/company/company.script@postUpdate")
end)

------------------------------------------------------------------------
-- saves made while prospection_cooldown was on (core/retired.lua)
------------------------------------------------------------------------

local function oldSave(slice)
	local w = T.mock.world()
	w.state.data = { core = { on = { prospection_cooldown = true, cleaning_plant_off = true },
		subs = { startProspection = true, ["prospection_cooldown.quote"] = true, onPreBuildProposal = true } },
		f = { prospection_cooldown = slice }, v = { prospection_cooldown = 1 } }
	return w
end

T.test("old save: the retired slice goes once, its bills not sent are dropped (nothing billed), one line", function()
	local w = oldSave({
		queue = { { cargo = "::/cargos/coal/coal.cargo", town = 42, t = 1000 } },
		billed = { "::/cargos/clay/clay.cargo@7@500" },
		odds = { { cargo = "::/cargos/coal/coal.cargo", town = 42, t = 1000, p = 0.6, near = true, year = 1905 } },
		inBuild = 12345,
	})
	local fs = T.registry.loadIndex().list
	local s = T.gameScript(fs, w)
	s.update(nil, w.state, 1)
	T.eq(w.state.data.core.on.prospection_cooldown, nil)
	T.eq(w.state.data.f.prospection_cooldown, nil)
	T.eq(w.state.data.v.prospection_cooldown, nil)
	T.eq(w.logsWith("[AgeOfMobility] retired prospection_cooldown: 1 bills not sent dropped"), 1)
	-- the events it was subscribed to still come (vanilla's
	-- startProspection, a build's pre / post): no feature answers, no error
	T.eq(s.handleEvent(nil, w.state, "", "Company", "startProspection", { entity = 42, initiatedTimestamp = 2000, cargoType = "::/cargos/coal/coal.cargo" }), nil)
	s.handleEvent(nil, w.state, "", "", "onPreBuildProposal", {})
	s.handleEvent(nil, w.state, "", "", "onPostBuildProposal", {})
	for _ = 1, 3 do s.update(nil, w.state, 1) end
	T.eq(T.gameScript(fs, w).update(nil, w.state, 1), nil)
	-- nothing booked: no journal command went out
	for _, c in ipairs(w.sent) do T.truthy(c.name ~= "makeJournalBookAssetCmd" and c.kind ~= "journal", tostring(c.name)) end
	T.eq(w.logsWith("billed"), 0)
	T.eq(w.logsWith("retired prospection_cooldown:"), 1, "once")
	T.eq(w.logsWith(" failed ("), 0)
end)

T.test("old save: an empty, missing or broken slice is retired too", function()
	for _, slice in ipairs({ {}, false, 42, "x", { queue = 7 } }) do
		local w = oldSave(slice ~= false and slice or nil)
		T.gameScript(T.registry.loadIndex().list, w).update(nil, w.state, 1)
		T.eq(w.state.data.core.on.prospection_cooldown, nil, tostring(slice))
		T.eq(w.state.data.f.prospection_cooldown, nil, tostring(slice))
		T.eq(w.logsWith("retired prospection_cooldown: 0 bills not sent dropped"), 1, tostring(slice))
	end
end)

-- vanilla's company state of such a save names this mod's permit keys
-- (consumedPermits, and the permitKey of a prospection under way), and the
-- company script looks each name up every update
-- (company_static_util.getPermitKeyDesc): the keys stay, as permit keys
-- with a cooldown, so the old uses run out and nothing is unknown
T.test("old save: the retired feature's permit keys are still there, each a permit key with a cooldown and no ranks", function()
	local names = { "clay", "coal", "crude_oil", "farm", "fish", "iron_ore", "logs", "rubber", "sand", "stone", "wool" }
	for _, k in ipairs(names) do
		local path = T.root .. "/content/features/prospection_cooldown/keys/" .. k .. ".res.lua"
		local env = setmetatable({ _ = function(s) return s end }, { __index = _G })
		local chunk = assert(loadfile(path, "t", env), path)
		chunk()
		local r = env.data()
		T.eq(r.type, "company_permit_key", k)
		T.eq(next(r.data.rankAndPermits), nil, k .. ": counts nothing")
		T.near(r.data.cooldownInSeconds, 5 * 4 * 365.25, 1e-9, k)
		T.eq(r.data.name, "Prospecting", k .. ": vanilla's word, no string of a gone feature")
	end
	-- and nothing else of the feature: its code, menu plugin and company script wrap
	for _, gone in ipairs({ "prospection_cooldown.lua", "prospection_cooldown/menu.res.lua", "prospection_cooldown/menu.script.lua",
		"prospection_cooldown/company.script.lua", "prospection_cooldown/wrap.lua", "prospection_cooldown/keys.lua" }) do
		T.eq(io.open(T.root .. "/content/features/" .. gone, "rb"), nil, gone)
	end
end)

T.test("old settings: the retired keys are ignored", function()
	local fs = T.registry.loadIndex().list
	local o = T.options(fs, { prospection_cooldown = 2, prospection_cooldown__cooldown = 4, prospection_cooldown__cost = 3,
		prospection_cooldown__odds_early = 6, prospection_cooldown__odds_near = 5, prospection_cooldown__odds_none = 6 })
	T.eq(o.prospection_cooldown, nil)
	T.eq(o.prospecting_off.enabled, true)
	T.eq(o.industry_closure.enabled, true)
end)

------------------------------------------------------------------------
-- no text left of the repeatable prospecting
------------------------------------------------------------------------

local function read(rel)
	local fh = io.open(T.root .. "/" .. rel, "rb")
	if not fh then return nil end
	local s = fh:read("*a")
	fh:close()
	return s
end

T.test("texts: the repeatable, paid prospecting is gone from every player-facing text and the settings", function()
	local files = { "mod.json", "strings.json", "_metadata/modinfo.json", "tools/generate.lua", "docs/modio_description.md",
		"docs/design.md", "README.md", "README.ja.md", "CHANGELOG.md", "content/features/aom_window/tabs.lua",
		"content/features/aom_window/backgrounds.lua", "content/features/industry_closure.lua",
		"content/features/industry_spawn_weights.lua", "content/features/industry_upgrades/pollution.lua" }
	local needles = { "prospection_cooldown", "Repeatable prospecting", "repeatable prospecting", "資源調査を何度でも",
		"資源調査のクールダウン", "資源調査の費用", "Prospecting cooldown", "Prospecting cost", "見つかる見込み", "Chance of finding",
		"資源調査も", "資源探査", "attracting, prospecting" }
	for _, p in ipairs(files) do
		local s = read(p)
		T.truthy(s, p)
		for _, needle in ipairs(needles) do T.eq(s:find(needle, 1, true), nil, p .. ": " .. needle) end
	end
	-- the feature's own line and row are there in both languages
	local strings = read("strings.json")
	T.truthy(strings:find("バニラの資源調査を無効化", 1, true) and strings:find("No vanilla prospecting", 1, true))
	local docs = read("docs/modio_description.md")
	T.truthy(docs:find("| No vanilla prospecting |", 1, true) and docs:find("| バニラの資源調査を無効化 |", 1, true))
end)

T.test("texts: the attraction says which tab is which (Prospecting = raw, Industry attraction = processing)", function()
	local ic = T.feature("industry_closure")
	T.truthy(ic.description.ja:find("原料の産業", 1, true) and ic.description.ja:find("「資源調査」のタブ", 1, true)
		and ic.description.ja:find("加工の産業は「産業の誘致」のタブ", 1, true))
	T.truthy(ic.description.en:find("\"Prospecting\" tab", 1, true) and ic.description.en:find("\"Industry attraction\" tab", 1, true))
	T.truthy(f.description.ja:find("「資源調査」タブで、原料の産業を誘致", 1, true))
	T.truthy(f.description.en:find("\"Prospecting\" tab", 1, true))
	local tabs = read("content/features/aom_window/tabs.lua")
	T.truthy(tabs:find("「資源調査」（原料の産業）か「産業の誘致」（加工の産業）のタブ", 1, true))
end)
