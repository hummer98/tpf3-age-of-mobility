-- era_and_region: region decided once per save, a setting change announced
-- (the pollution rating phased in), one notice per new decade.
local T = ...

local f = T.feature("era_and_region")
-- The notice tests below count notifications: they run with "both"
-- (window and notification) as the default of the setting; the default
-- itself ("window") is checked on a fresh copy of the params.
local NOTICES = { window = 1, off = 2, both = 3, notification = 4 }
local noticesParam
for _, p in ipairs(f.params) do
	if p.key == "notices" then noticesParam = p end
end
local REAL_DEFAULT = noticesParam.default
noticesParam.default = NOTICES.both
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local logic = require "hummer_age_of_mobility::/features/era_and_region/logic.lua"
local texts = require "hummer_age_of_mobility::/features/era_and_region/texts.lua"

-- runs fn with region r's decade d taken out (borrowed from Europe), and
-- puts it back even when fn fails, so later tests see the real texts
local function withoutDecade(r, d, fn)
	local saved = texts.decades[r][d]
	texts.decades[r][d] = nil
	local ok, err = pcall(fn)
	texts.decades[r][d] = saved
	if not ok then error(err, 0) end
end

local NOTICE = "hummer_age_of_mobility::/features/era_and_region/notice.script"
local SETTING = { auto = 1, europe = 2, north_america = 3, japan = 4 }

-- a world with a year and a config dict (nil = getConfigDict raises);
-- w.year / w.configDict can be changed between calls
local function world(y, configDict)
	local w = T.mock.world()
	w.year = y
	w.configDict = configDict
	logic.resetCache()
	return w
end

-- one update in a new worker, game time moved past the look window
local function tick(w)
	w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
	logic.resetCache()
	T.gameScript({ f }, w).update(nil, w.state, 1)
end

local function slice(w)
	return w.state.data and w.state.data.f.era_and_region
end

-- notices sent so far, by kind
local function notices(w, kind)
	local out = {}
	for _, c in ipairs(w.sent) do
		if c.name == "add" and c.id == "Notifications" and c.p.type == NOTICE and (kind == nil or c.p.params.kind == kind) then
			out[#out + 1] = c.p.params
		end
	end
	return out
end

local EUROPE_NAMES = { nameList = "::/names/europe/europe.names", climate = "::/climates/temperate/temperate.clima" }
local USA_NAMES = { nameList = "::/names/usa/usa.names" }

T.test("options: auto, and era intros in the window by default; old Show / Hide indices keep their meaning", function()
	noticesParam.default = REAL_DEFAULT
	local o = T.options({ f }, {}).era_and_region
	noticesParam.default = NOTICES.both
	T.eq(o.enabled, true)
	T.eq(o.region, "auto")
	T.eq(o.notices, "window")
	T.eq(T.options({ f }, { era_and_region__region = 3 }).era_and_region.region, "north_america")
	-- a save made with the old switch: 1 = Show, 2 = Hide
	T.eq(T.options({ f }, { era_and_region__notices = 1 }).era_and_region.notices, "window")
	T.eq(T.options({ f }, { era_and_region__notices = 2 }).era_and_region.notices, "off")
	T.eq(T.options({ f }, { era_and_region__notices = 4 }).era_and_region.notices, "notification")
	T.eq(logic.noticeMode({ notices = true }), "window")
	T.eq(logic.noticeMode({ notices = false }), "off")
	T.eq(logic.noticeMode(nil), "window")
	T.eq(logic.noticeMode({ notices = "odd" }), "window")
end)

-- one update with the AoM window in the index (on unless the params say so)
local aom = T.feature("aom_window")
local function tickWithWindow(w)
	w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
	logic.resetCache()
	T.gameScript({ f, aom }, w).update(nil, w.state, 1)
end

T.test("intro modes: window records s.pending only, both adds the notification, notification no pending", function()
	for mode, idx in pairs(NOTICES) do
		local w = world(1900, EUROPE_NAMES)
		w.modParams = { era_and_region__notices = idx }
		local tick = tickWithWindow
		tick(w)
		local s = slice(w)
		local wantPending = mode == "window" or mode == "both"
		T.eq(s.pending ~= nil, wantPending, mode .. ": pending")
		if wantPending then T.eq(s.pending.decade, 1900); T.eq(s.pending.region, "europe") end
		local wantNotice = (mode == "both" or mode == "notification") and 1 or 0
		T.eq(#notices(w, "era"), wantNotice, mode .. ": era notification")
		T.eq(#notices(w, "region"), mode == "off" and 0 or 1, mode .. ": region intro stays a notification")
		-- the next decade replaces the pending one (the window shows the newest)
		w.year = 1911
		tick(w)
		if wantPending then T.eq(slice(w).pending.decade, 1910, mode) end
		-- a reload in the same decade: nothing new
		local before = slice(w).pending
		tick(w)
		T.eq(slice(w).pending and slice(w).pending.decade, before and before.decade, mode .. ": reload")
	end
end)

T.test("resolve: setting wins, auto reads the name list", function()
	T.eq(region.resolve("japan", USA_NAMES), "japan")
	T.eq(region.resolve("europe", USA_NAMES), "europe")
	T.eq(region.resolve("auto", USA_NAMES), "north_america")
	T.eq(region.resolve("auto", EUROPE_NAMES), "europe")
	T.eq(region.resolve("auto", { nameList = "::/names/japan/japan.names" }), "japan")
	T.eq(region.resolve("auto", { nameList = "/names/germany/germany.names" }), "europe")
	T.eq(region.resolve("auto", { nameList = "::/names/korea/korea.names.lua" }), "japan")
	T.eq(region.resolve("auto", { nameList = "::/names/oceania/oceania.names" }), "north_america")
end)

T.test("resolve: unknown list -> climate -> Europe; nil and empty", function()
	T.eq(region.resolve("auto", { nameList = "othermod::/names/mars/mars.names", climate = "::/climates/dry/dry.clima" }), "north_america")
	T.eq(region.resolve("auto", { nameList = "othermod::/names/mars/mars.names" }), "europe")
	T.eq(region.resolve("auto", { climate = "tropical" }), "japan")
	T.eq(region.resolve("auto", {}), "europe")
	T.eq(region.resolve("auto", nil), "europe")
	T.eq(region.resolve(nil, nil), "europe")
	T.eq(region.resolve("mars", USA_NAMES), "north_america", "unknown setting = auto")
	T.eq(region.fromNameList(""), nil)
	T.eq(region.fromNameList(42), nil)
	T.eq(region.fromClimate(nil), nil)
end)

T.test("readConfigDict: plain table, userdata map, raising, missing", function()
	local w = world(1900, EUROPE_NAMES)
	T.eq(region.readConfigDict().nameList, EUROPE_NAMES.nameList)
	-- a userdata map: keys read by index, pairs sees nothing
	local u = newproxy(true)
	getmetatable(u).__index = function(_, k) return k == "nameList" and "::/names/usa/usa.names" or nil end
	w.configDict = u
	T.eq(region.resolve("auto", region.readConfigDict()), "north_america")
	w.configDict = nil
	T.eq(region.readConfigDict(), nil, "raising")
	api.engine.config.getConfigDict = nil
	T.eq(region.readConfigDict(), nil, "missing")
end)

T.test("first load: region recorded with setting and year, region intro once", function()
	local w = world(1900, USA_NAMES)
	tick(w)
	local s = slice(w)
	T.eq(s.region, "north_america")
	T.eq(s.setting, "auto")
	T.eq(s.recordedYear, 1900)
	T.eq(#notices(w, "region"), 1)
	T.eq(notices(w, "region")[1].region, "north_america")
	tick(w); tick(w)
	T.eq(#notices(w, "region"), 1, "not again")
	T.eq(w.logsWith("era_and_region: region = north_america (auto, nameList ::/names/usa/usa.names)"), 1)
end)

T.test("first load: each explicit region", function()
	for name, idx in pairs(SETTING) do
		local w = world(1931, USA_NAMES)
		w.modParams = { era_and_region__region = idx }
		tick(w)
		T.eq(slice(w).region, name == "auto" and "north_america" or name, name)
	end
end)

T.test("first load: unreadable config dict under auto waits, explicit does not", function()
	local w = world(1900, nil)
	tick(w)
	T.eq(slice(w) and slice(w).region, nil, "not recorded")
	T.eq(#notices(w), 0, "no era notice before the region")
	w.configDict = USA_NAMES
	tick(w)
	T.eq(slice(w).region, "north_america")
	T.eq(#notices(w, "era"), 1, "1900s once the region is known")
	local x = world(1900, nil)
	x.modParams = { era_and_region__region = SETTING.japan }
	tick(x)
	T.eq(slice(x).region, "japan")
end)

T.test("recorded region stays when the name list reads differently later", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.configDict = USA_NAMES
	w.year = 1905
	tick(w)
	T.eq(slice(w).region, "europe")
	T.eq(#notices(w, "change"), 0)
end)

T.test("setting changed at a load: notice, switch year, blend over the years", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.year = 1923
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	local s = slice(w)
	T.eq(s.region, "japan"); T.eq(s.from, "europe"); T.eq(s.switchYear, 1923); T.eq(s.setting, "japan")
	local c = notices(w, "change")
	T.eq(#c, 1); T.eq(c[1].from, "europe"); T.eq(c[1].to, "japan"); T.eq(c[1].year, 1923)
	tick(w)
	T.eq(#notices(w, "change"), 1, "once per change")
	local to, from, t = region.mix(s, 1925)
	T.eq(to, "japan"); T.eq(from, "europe"); T.near(t, 2 / region.TRANSITION_YEARS)
	T.near(region.blend(s, 1925, { europe = 10, japan = 20 }), 10 + 10 * 2 / region.TRANSITION_YEARS)
	-- after the transition the record drops the old region
	w.year = 1923 + region.TRANSITION_YEARS
	tick(w)
	T.eq(slice(w).from, nil); T.eq(slice(w).switchYear, nil)
	T.eq(select(3, region.mix(slice(w), w.year)), 1)
end)

-- UI Overhaul's notification ridge (core/notification_groups.lua groups.key):
-- one icon per type + params.param + params.status
local function uioKey(kind, params)
	return kind .. "|" .. tostring(params.param or "") .. "|" .. tostring(params.status or "")
end

T.test("notices carry params.param: an icon per decade / region / change on UI Overhaul's ridge, the text unchanged", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.year = 1911
	tick(w)
	w.year = 1923
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	local all = notices(w)
	T.eq(#all, 5, "region, 1900s, 1910s, change, 1920s")
	local keys = {}
	for _, p in ipairs(all) do
		T.eq(type(p.param), "string", tostring(p.kind))
		T.eq(p.param, logic.groupParam(p))
		local k = uioKey(NOTICE, p)
		T.eq(keys[k], nil, "a group of its own: " .. k)
		keys[k] = true
	end
	T.eq(notices(w, "region")[1].param, "region")
	T.eq(notices(w, "change")[1].param, "change:japan")
	local eras = notices(w, "era")
	T.eq(eras[1].param, "era1900"); T.eq(eras[2].param, "era1910"); T.eq(eras[3].param, "era1920")
	-- the param is for the grouping only: the notice script shows the same
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	for _, p in ipairs(all) do
		local bare = {}
		for k, v in pairs(p) do if k ~= "param" then bare[k] = v end end
		for _, lang in ipairs({ "ja", "en" }) do
			local a, b = build(p, lang), build(bare, lang)
			T.eq(a.title, b.title); T.eq(a.description, b.description)
		end
	end
	-- odd params: still a string, never an error
	T.eq(logic.groupParam({ kind = "era" }), "eranil"); T.eq(logic.groupParam({}), "nil")
end)

T.test("setting changed again during a switch: restarts from the last target", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.year = 1920
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	w.year = 1923
	w.modParams = { era_and_region__region = SETTING.north_america }
	tick(w)
	local s = slice(w)
	T.eq(s.region, "north_america"); T.eq(s.from, "japan"); T.eq(s.switchYear, 1923)
	T.eq(#notices(w, "change"), 2)
	T.eq(notices(w, "change")[2].from, "japan")
end)

T.test("switched back during a switch: the blend stays continuous", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.year = 1920
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	w.year = 1922
	local before = region.blend(slice(w), 1922, { europe = 0, japan = 1 })
	w.modParams = { era_and_region__region = SETTING.europe }
	tick(w)
	local s = slice(w)
	T.eq(s.region, "europe"); T.eq(s.from, "japan")
	T.near(region.blend(s, 1922, { europe = 0, japan = 1 }), before, 1e-9, "no jump")
	T.near(before, 2 / region.TRANSITION_YEARS)
	-- and it ends sooner: only the part already moved is undone
	T.eq(select(3, region.mix(s, 1924)), 1)
end)

T.test("decades outside 1900-2030: tracked, no notice", function()
	local w = world(2030, EUROPE_NAMES)
	tick(w)
	T.eq(#notices(w, "era"), 1)
	-- the game is taken to end about 2035 (D-20261116-68): played on, the
	-- 2040s and later are tracked without an introduction and without an error
	for _, y in ipairs({ 2035, 2040, 2045, 2050, 2060, 2100 }) do
		w.year = y
		tick(w)
		T.eq(slice(w).decade, math.floor(y / 10) * 10)
		T.eq(#notices(w, "era"), 1, "no notice in " .. y)
	end
	-- a save that starts after the last written decade gets none either
	local late = world(2040, EUROPE_NAMES)
	tick(late)
	T.eq(#notices(late, "era"), 0)
	-- no game starts before 1900: the 1890s get nothing, 1900 the first text
	local x = world(1890, EUROPE_NAMES)
	tick(x)
	T.eq(#notices(x, "era"), 0)
	x.year = 1900
	tick(x)
	T.eq(#notices(x, "era"), 1)
end)

T.test("auto with an unreadable config dict: one warning per worker", function()
	local w = world(1900, nil)
	tick(w)
	local gs = T.gameScript({ f }, w)
	for _ = 1, 3 do
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		gs.update(nil, w.state, 1)
	end
	T.eq(w.logsWith("config dict unreadable"), 1)
end)

T.test("name list pattern: only .names / .names.lua endings", function()
	T.eq(region.fromNameList("::/names/usa/usa.names.lua"), "north_america")
	T.eq(region.fromNameList("usa"), "north_america", "bare stem")
	T.eq(region.fromNameList("::/names/usa/usa.namesxyz"), nil)
	T.eq(region.fromClimate("::/climates/dry/dry.clima.lua"), "north_america")
	T.eq(region.fromClimate("::/climates/dry/dry.climaual"), nil)
end)

T.test("setting changed to a value that resolves the same: no notice", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w)
	w.modParams = { era_and_region__region = SETTING.europe }
	tick(w)
	T.eq(slice(w).setting, "europe")
	T.eq(slice(w).from, nil)
	T.eq(#notices(w, "change"), 0)
end)

T.test("readers: nil, empty, no switch, before the switch year", function()
	T.eq(region.current(nil), "europe")
	T.eq(region.current({}), "europe")
	T.eq(region.current({ region = "mars" }), "europe")
	T.eq(region.current({ region = "japan" }), "japan")
	local to, from, t = region.mix(nil, 1900)
	T.eq(to, "europe"); T.eq(from, "europe"); T.eq(t, 1)
	to, from, t = region.mix({ region = "japan", from = "europe", switchYear = 1950 }, 1949)
	T.eq(from, "europe"); T.eq(t, 0)
	to, from, t = region.mix({ region = "japan", from = "europe", switchYear = 1950 }, nil)
	T.eq(t, 1, "no year: the new region")
	T.eq(region.blend({ region = "japan" }, 1900, { europe = 3 }), 3, "missing region value = Europe's")
	T.eq(region.blend({}, 1900, nil), nil)
	T.eq(region.decade(1919), 1910); T.eq(region.decade(nil), nil)
end)

T.test("decade: notice once at 1900, none on the same year again or in another worker", function()
	local w = world(1900, EUROPE_NAMES)
	tick(w); tick(w); tick(w)
	local e = notices(w, "era")
	T.eq(#e, 1); T.eq(e[1].decade, 1900); T.eq(e[1].region, "europe")
	w.year = 1909
	tick(w)
	T.eq(#notices(w, "era"), 1)
	w.year = 1910
	tick(w); tick(w)
	T.eq(#notices(w, "era"), 2)
	T.eq(notices(w, "era")[2].decade, 1910)
end)

T.test("decade: a save from 1905 waits for 1910; a skipped 1910 still gives one 1910s notice", function()
	local w = world(1905, EUROPE_NAMES)
	tick(w)
	T.eq(#notices(w, "era"), 0)
	T.eq(slice(w).decade, 1900)
	w.year = 1911
	tick(w)
	T.eq(#notices(w, "era"), 1); T.eq(notices(w, "era")[1].decade, 1910)
	-- a jump over several decades: one notice for the decade reached
	w.year = 1947
	tick(w)
	T.eq(#notices(w, "era"), 2); T.eq(notices(w, "era")[2].decade, 1940)
	-- back in time (an older save state): nothing
	w.year = 1931
	tick(w)
	T.eq(#notices(w, "era"), 2)
end)

T.test("decade: the look window skips repeated reads in one worker", function()
	local w = world(1900, EUROPE_NAMES)
	local gs = T.gameScript({ f }, w)
	gs.update(nil, w.state, 1)
	local sets = w.state.sets
	w.year = 1910
	gs.update(nil, w.state, 1)
	T.eq(#notices(w, "era"), 1, "inside the window: not looked")
	w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
	gs.update(nil, w.state, 1)
	T.eq(#notices(w, "era"), 2)
	T.truthy(w.state.sets > sets)
end)

T.test("notices off: region recorded, decades tracked, no intro notices", function()
	local w = world(1900, EUROPE_NAMES)
	w.modParams = { era_and_region__notices = 2 }
	tick(w)
	w.year = 1910
	tick(w)
	T.eq(slice(w).region, "europe"); T.eq(slice(w).decade, 1910)
	T.eq(#notices(w, "era"), 0); T.eq(#notices(w, "region"), 0)
	-- a setting change is still announced
	w.modParams = { era_and_region__notices = 2, era_and_region__region = SETTING.japan }
	tick(w)
	T.eq(#notices(w, "change"), 1)
	-- switched back on: no backlog of skipped decades
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	T.eq(#notices(w, "era"), 0)
end)

T.test("feature off: no state, no notices", function()
	local w = world(1900, EUROPE_NAMES)
	w.modParams = { era_and_region = 1 }
	tick(w)
	T.eq(slice(w), nil)
	T.eq(#w.sent, 0)
end)

T.test("no year (api missing or raising): nothing happens", function()
	local w = world(nil, EUROPE_NAMES)
	tick(w)
	T.eq(slice(w), nil)
	api.engine.util.getYear = function() error("not ready") end
	tick(w)
	T.eq(slice(w), nil)
	T.eq(#w.sent, 0)
end)

T.test("sending fails: logged, state still advances (no retry storm)", function()
	local w = world(1900, EUROPE_NAMES)
	api.cmd.sendCommand = function() error("no cmd") end
	tick(w)
	T.eq(slice(w).decade, 1900)
	T.eq(w.logsWith("not sent: "), 2, "region intro and era")
	tick(w)
	T.eq(w.logsWith("not sent: "), 2)
end)

T.test("texts: every region x decade 1900-2030 has ja and en", function()
	T.eq(texts.FIRST_DECADE, 1900); T.eq(texts.LAST_DECADE, 2030)
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t, from = texts.decadeText(r, d)
			local b = texts.body(t)
			T.truthy(b and type(b.ja) == "string" and #b.ja > 20 and type(b.en) == "string" and #b.en > 20, r .. " " .. d)
			T.eq(from, r, "every region has its own text")
		end
		T.truthy(texts.regionIntro[r].ja and texts.regionIntro[r].en, r .. " intro")
		T.truthy(region.NAMES[r].ja and region.NAMES[r].en, r .. " name")
	end
	local n = 0
	for _ in pairs(texts.decades.europe) do n = n + 1 end
	T.eq(n, 14, "1900..2030")
	T.eq(select(2, texts.decadeText("europe", 1910)), "europe")
	T.eq(texts.clampDecade(1700), 1900); T.eq(texts.clampDecade(1850), 1900); T.eq(texts.clampDecade(2199), 2030); T.eq(texts.decadeText("europe", nil), nil)
end)

T.test("notice script: title and text by language, fallback marked", function()
	local s = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local ja = s({ kind = "era", region = "europe", decade = 1910 }, "ja")
	T.eq(ja.title, "1910年代（欧州）")
	-- the background, then the region's expected speed switches
	local bg = texts.decades.europe[1910].background.ja
	T.eq(ja.description:sub(1, #bg), bg)
	T.eq(ja.description, bg .. "\n\n" .. table.concat(texts.expectedLines("europe", 1910).ja, "\n"))
	local en = s({ kind = "era", region = "japan", decade = 1960 }, "en")
	T.eq(en.title, "The 1960s (Japan)")
	local jbg = texts.decades.japan[1960].background.en
	T.eq(en.description:sub(1, #jbg), jbg, "Japan's own text")
	T.eq(en.description:find("not written yet", 1, true), nil, "not borrowed")
	-- a region whose decade is missing borrows Europe's, marked
	withoutDecade("japan", 1960, function()
		local b = s({ kind = "era", region = "japan", decade = 1960 }, "en")
		T.truthy(b.description:find("Japan texts are not written yet", 1, true), b.description)
	end)
	T.truthy(s({ kind = "region", region = "north_america" }, "ja").title:find("北米", 1, true))
	local c = s({ kind = "change", from = "europe", to = "japan", year = 1923, years = 5 }, "ja")
	T.truthy(c.description:find("欧州 → 日本", 1, true) and c.description:find("1923年から5年", 1, true), c.description)
	T.eq(s(nil, "ja"), nil); T.eq(s({}, "en"), nil); T.eq(s({ kind = "era" }, "en"), nil)
	local far = s({ kind = "era", region = "mars", decade = 2400 }, "xx")
	T.eq(far.title, "The 2400s (Europe)", "real decade in the title")
	T.eq(far.description, texts.decades.europe[2030].background.en, "nearest written text, no switch in 2030")
	local early = s({ kind = "era", region = "europe", decade = 1850 }, "en")
	local bg = texts.decades.europe[1900].background.en
	T.eq(early.description:sub(1, #bg), bg, "before 1900: the 1900s text")
	T.truthy(early.description:find("Expected speed between towns 2.4km/h", 1, true), "and the starting values")
	T.eq(early.description:find("Expected speed in town", 1, true), nil, "not in town (D-20261126-04)")
end)

T.test("notice script: language from the profile, useDataState never raises", function()
	local w = world(1900, EUROPE_NAMES)
	local lang = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@language")
	local use = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@useDataState")
	_G.app = { getUserProfile = function() return { getLanguage = function() return { code = "ja" } end } end }
	T.eq(lang(), "ja")
	T.eq(use({ kind = "era", region = "europe", decade = 1900 }).title, "1900年代（欧州）")
	_G.app = { getUserProfile = function() error("no profile") end }
	api.util.getLanguage = function() return { code = "de_DE" } end
	T.eq(lang(), "de", "TF3's other languages are told apart (core/l10n.lua)")
	-- a German player gets the English texts while de has no translation,
	-- and the translation where there is one (made-up files: the real one
	-- changes with the translators' work)
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local path = l10n.modulePath("de")
	local function germanTitle(file)
		package.loaded[path] = file
		l10n.reset()
		local ok, res = pcall(use, { kind = "era", region = "europe", decade = 1900 })
		package.loaded[path] = nil
		l10n.reset()
		T.truthy(ok and res, "shown")
		return res.title
	end
	T.eq(germanTitle({}), "The 1900s (Europe)")
	T.eq(germanTitle({ [T.registry.stringKey("era_and_region", "title_era")] = { text = "{2}, {1}", src = l10n.hash(texts.titles.era.en) } }),
		"Europe, 1900")
	T.truthy(germanTitle(nil):find("1900", 1, true), "the real file")
	api.util.getLanguage = function() return { code = "xx" } end
	T.eq(lang(), "en", "a language TF3 does not have")
	_G.app = nil
	api.util.getLanguage = nil
	T.eq(lang(), "en")
	T.eq(use("odd"), nil)
	T.eq(w.logsWith("x"), 0)
end)

T.test("notice res: an Info notification type shown by default", function()
	local chunk = assert(loadfile(T.root .. "/content/features/era_and_region/notice.res.lua"))
	local asked
	local env = setmetatable({ _ = function(k) asked = k; return "label" end }, { __index = _G })
	setfenv(chunk, env)
	chunk()
	local d = env.data()
	T.eq(d.type, "notification")
	T.eq(d.data.guiType, "Info")
	T.eq(d.data.initiallyIgnoredType, false)
	-- the name in the notification settings comes from strings.json
	T.eq(d.data.label, "label")
	T.eq(asked, T.registry.stringKey("era_and_region", "notice_label"))
	T.truthy(f.strings.notice_label.ja and f.strings.notice_label.en)
	-- the type the game script sends is this res with .res -> .script
	T.eq(logic.NOTICE_TYPE, "hummer_age_of_mobility::/features/era_and_region/notice.script")
end)

T.test("strings: every text the notice script asks _ for is in F.strings, and _ wins", function()
	local asked, missing = {}, {}
	_G._ = function(k)
		asked[k] = true
		return "[" .. k .. "]"
	end
	local s = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local all = {}
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do all[#all + 1] = { kind = "era", region = r, decade = d } end
		all[#all + 1] = { kind = "region", region = r }
		all[#all + 1] = { kind = "change", from = r, to = "europe", year = 1950, years = 5 }
	end
	for _, p in ipairs(all) do T.truthy(s(p, "ja"), p.kind) end
	local known = {}
	for k in pairs(f.strings) do known[T.registry.stringKey("era_and_region", k)] = true end
	for k in pairs(asked) do if not known[k] then missing[#missing + 1] = k end end
	T.eq(#missing, 0, "keys not in F.strings: " .. table.concat(missing, ", "))
	-- the translated text is used, not the table's
	local era = s({ kind = "era", region = "europe", decade = 1910 }, "ja")
	local want = "[" .. T.registry.stringKey("era_and_region", "era_europe_1910") .. "]"
	T.eq(era.description:sub(1, #want), want)
	T.eq(era.title, "[" .. T.registry.stringKey("era_and_region", "title_era") .. "]")
	T.truthy(asked[T.registry.stringKey("era_and_region", "region_europe")], "region names through _ too")
	_G._ = nil
	-- and the generated strings.json holds them
	local G = dofile(T.root .. "/tools/generate.lua")
	local sj = G.stringsJson({ f })
	T.truthy(sj:find('"' .. T.registry.stringKey("era_and_region", "era_europe_2030") .. '"', 1, true))
	T.truthy(sj:find(texts.label.ja, 1, true))
end)

T.test("broken state: no region recorded, no notice, however many looks", function()
	local w = world(1900, EUROPE_NAMES)
	w.state.get = function() error("busy") end
	for _ = 1, 4 do tick(w) end
	T.eq(#w.sent, 0)
	T.eq(w.state.data, nil)
	-- readable again: one region intro and one era notice, as on a new game
	w.state.get = T.mock.engineState().get
	tick(w)
	tick(w)
	T.eq(#w.sent, 2)
end)

------------------------------------------------------------------------
-- the config dict as the engine hands it (2026-11-15: the game's log had
-- nameList and climate, the feature read neither and recorded Europe)
------------------------------------------------------------------------

-- the dict of that save, as the base preRunFn gets it: a list of pairs
local function gameDict(names, climate)
	return {
		{ "climate", climate or "::/climates/subarctic/subarctic.clima" },
		{ "economy", "::/economy/temperate.eco" },
		{ "nameList", names or "::/names/europe/europe.names" },
	}
end

-- an engine pair as userdata: only .first / .second (no [1] / [2])
local function udPair(k, v)
	local u = newproxy(true)
	getmetatable(u).__index = function(_, key)
		if key == "first" then return k end
		if key == "second" then return v end
		error("no field " .. tostring(key))
	end
	return u
end

T.test("readConfigDict: a list of pairs (the base preRunFn's shape)", function()
	world(2045, gameDict())
	local cd = region.readConfigDict()
	T.eq(cd.nameList, "::/names/europe/europe.names")
	T.eq(cd.climate, "::/climates/subarctic/subarctic.clima")
	world(2045, gameDict("::/names/usa/usa.names"))
	T.eq(region.resolve("auto", region.readConfigDict()), "north_america")
end)

T.test("readConfigDict: userdata list of table pairs and of userdata pairs", function()
	local w = world(1900, T.mock.userdata(gameDict("::/names/japan/japan.names")))
	T.eq(region.resolve("auto", region.readConfigDict()), "japan", "userdata list, table pairs")
	w.configDict = T.mock.userdata({
		udPair("economy", "::/economy/temperate.eco"),
		udPair("nameList", "::/names/korea/korea.names"),
		udPair("climate", "::/climates/temperate/temperate.clima"),
	})
	local cd = region.readConfigDict()
	T.eq(cd.nameList, "::/names/korea/korea.names")
	T.eq(cd.climate, "::/climates/temperate/temperate.clima")
	T.eq(region.resolve("auto", cd), "japan")
end)

T.test("readConfigDict: a list with only the climate decides by climate", function()
	world(1900, { { "climate", "::/climates/dry/dry.clima" }, { "economy", "::/economy/dry.eco" } })
	local r, source = region.resolve("auto", region.readConfigDict())
	T.eq(r, "north_america")
	T.truthy(source:find("climate ::/climates/dry/dry.clima", 1, true), source)
end)

T.test("readConfigDict: a map key wins over the list, the first list entry over a later one", function()
	local d = gameDict("::/names/usa/usa.names")
	d[#d + 1] = { "nameList", "::/names/japan/japan.names" }
	world(1900, d)
	T.eq(region.readConfigDict().nameList, "::/names/usa/usa.names")
	d.nameList = "::/names/germany/germany.names"
	T.eq(region.readConfigDict().nameList, "::/names/germany/germany.names")
end)

T.test("readConfigDict: shapes with neither key -> nil and a reason", function()
	local w = world(1900, {})
	local cases = {
		{ {}, "empty table" },
		{ { 1, 2, 3 }, "list of numbers" },
		{ { { "economy", "::/economy/temperate.eco" } }, "pairs without the two keys" },
		{ { nameList = 5, climate = true }, "non-string values" },
		{ { { "nameList", 7 } }, "pair with a number value" },
		{ T.mock.userdata({}), "empty userdata" },
		{ newproxy(true), "userdata that cannot be read" },
	}
	for _, c in ipairs(cases) do
		w.configDict = c[1]
		local cd, why = region.readConfigDict()
		T.eq(cd, nil, c[2])
		T.truthy(type(why) == "string" and why:find("no nameList or climate in", 1, true), c[2] .. ": " .. tostring(why))
	end
	w.configDict = { { "economy", "x" } }
	local _, why = region.readConfigDict()
	T.truthy(why:find("table #=1 [1]=table ([1]=string", 1, true), why)
	-- an engine pair that is none of the read shapes: the log names types
	local odd = newproxy(true)
	getmetatable(odd).__tostring = function() return "sol.ConfigEntry*" end
	getmetatable(odd).__index = function() return nil end
	w.configDict = T.mock.userdata({ odd })
	local _, whyU = region.readConfigDict()
	T.truthy(whyU:find("#=1 [1]=userdata (sol.ConfigEntry*) ([1]=nil, first=nil, key=nil)", 1, true), whyU)
	-- a length that is not a number does not break the log line
	local bad = newproxy(true)
	getmetatable(bad).__len = function() return "x" end
	getmetatable(bad).__index = function() return nil end
	w.configDict = bad
	local _, whyB = region.readConfigDict()
	T.truthy(whyB:find("#=x", 1, true), whyB)
	w.configDict = nil
	local _, raised = region.readConfigDict()
	T.truthy(raised:find("getConfigDict raised", 1, true), raised)
	api.engine.config.getConfigDict = function() return nil end
	local _, gotNil = region.readConfigDict()
	T.eq(gotNil, "getConfigDict returned nil")
	api.engine.config.getConfigDict = nil
	local _, missing = region.readConfigDict()
	T.truthy(missing:find("no api", 1, true), missing)
end)

T.test("readConfigDict: a bogus length reads at most a bounded number of entries", function()
	local reads = 0
	local u = newproxy(true)
	getmetatable(u).__len = function() return 1e9 end
	getmetatable(u).__index = function() reads = reads + 1; return nil end
	world(1900, u)
	T.eq(region.readConfigDict(), nil)
	-- 256 entries, each tried as [1]/[2], first/second, key/value, plus
	-- the map keys and the shape for the log
	T.truthy(reads <= 256 * 6 + 20, "reads " .. reads)
end)

-- the bug: the save's dict had nameList and climate, and Europe was
-- recorded as the default; a USA list in that shape must give North America
T.test("regression: first load with a pair-list dict records the list's region", function()
	local w = world(2045, gameDict("::/names/usa/usa.names", "::/climates/dry/dry.clima"))
	tick(w)
	T.eq(slice(w).region, "north_america")
	T.eq(w.logsWith("region = north_america (auto, nameList ::/names/usa/usa.names), recorded in 2045"), 1)
	local e = world(2045, gameDict())
	tick(e)
	T.eq(slice(e).region, "europe")
	T.eq(e.logsWith("region = europe (auto, nameList ::/names/europe/europe.names)"), 1)
	T.eq(e.logsWith("default"), 0, "not the default")
end)

T.test("auto with an unread shape: waits, one warning with the shape per worker, then records", function()
	local w = world(2045, { 1, 2 })
	tick(w)
	T.eq(slice(w) and slice(w).region, nil, "not recorded as the default")
	local gs = T.gameScript({ f }, w)
	for _ = 1, 3 do
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		gs.update(nil, w.state, 1)
	end
	T.eq(w.logsWith("config dict unreadable (no nameList or climate in table #=2"), 1, "once in one worker")
	-- another worker says it again, once
	tick(w)
	T.eq(w.logsWith("config dict unreadable"), 2)
	T.eq(#notices(w), 0)
	w.configDict = gameDict("::/names/usa/usa.names")
	tick(w)
	T.eq(slice(w).region, "north_america")
	T.eq(#notices(w, "region"), 1)
end)

T.test("explicit setting with an unread shape: the setting is recorded, no warning", function()
	local w = world(1900, { 1, 2 })
	w.modParams = { era_and_region__region = SETTING.japan }
	tick(w)
	T.eq(slice(w).region, "japan")
	T.eq(w.logsWith("config dict unreadable"), 0)
end)

T.test("auto: an early 'raised' does not hide a later shape line in the same worker", function()
	local w = world(2045, nil)
	local gs = T.gameScript({ f }, w)
	logic.resetCache()
	w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
	gs.update(nil, w.state, 1)
	w.configDict = { 1, 2 }
	for _ = 1, 3 do
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		gs.update(nil, w.state, 1)
	end
	T.eq(w.logsWith("config dict unreadable (getConfigDict raised"), 1)
	T.eq(w.logsWith("config dict unreadable (no nameList or climate in"), 1)
end)

T.test("the record line says how the dict was read", function()
	local w = world(2045, gameDict())
	tick(w)
	T.eq(w.logsWith("recorded in 2045 (dict read as list)"), 1)
	local m = world(2045, USA_NAMES)
	tick(m)
	T.eq(m.logsWith("(dict read as map)"), 1)
	local x = world(2045, nil)
	x.modParams = { era_and_region__region = SETTING.japan }
	tick(x)
	T.eq(x.logsWith("region = japan (japan, setting), recorded in 2045"), 1)
	T.eq(x.logsWith("dict read as"), 0, "nothing read")
end)

T.test("texts: the draft's fuller layout goes to F.strings part by part; the notice shows its background", function()
	local saved = texts.decades.europe[1920]
	texts.decades.europe[1920] = {
		title = { ja = "空の旅", en = "Air travel" },
		impacts = {
			vehicles = { ja = { "新: A", "新: B" }, en = { "New: A", "New: B" } },
			systems = { ja = {}, en = {} },
		},
		background = { ja = "本文。", en = "Body." },
		button = { ja = "飛べ！", en = "Fly!" },
		sources = { { title = "S", url = "https://example.org" } },
	}
	local st = texts.strings(region.NAMES)
	local key = texts.eraKey("europe", 1920)
	T.eq(st[key].en, "Body.")
	T.eq(st[key .. "_title"].ja, "空の旅")
	T.eq(st[key .. "_button"].en, "Fly!")
	T.eq(st[key .. "_vehicles"].ja, "新: A\n新: B")
	T.eq(st[key .. "_systems"], nil, "empty lists give no string")
	-- the strings pass the core's check
	local g = { id = "era_and_region", name = f.name, strings = st }
	T.eq(#T.registry.validate(g, "era_and_region"), 0)
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	T.eq(build({ kind = "era", region = "europe", decade = 1920 }, "en").description, "Body.")
	-- the one-text layout { ja, en } still reads as its own body
	local plain = { ja = "一文。", en = "One text." }
	T.truthy(texts.isRich(texts.decades.europe[1920])); T.eq(texts.isRich(plain), false)
	T.eq(texts.body(plain), plain); T.eq(texts.body(nil), nil)
	T.eq(texts.joinLines(nil), nil); T.eq(texts.joinLines({ ja = {}, en = {} }), nil)
	texts.decades.europe[1920] = saved
end)

T.test("intro modes: without the AoM window (off or not in the index) window intros go out as notifications", function()
	for _, case in ipairs({ { "off", { aom_window = 1 } }, { "absent", nil } }) do
		for _, idx in ipairs({ NOTICES.window, NOTICES.both }) do
			local w = world(1900, EUROPE_NAMES)
			w.modParams = { era_and_region__notices = idx }
			if case[2] then
				for k, v in pairs(case[2]) do w.modParams[k] = v end
				tickWithWindow(w)
			else
				tick(w)
			end
			T.eq(slice(w).pending, nil, case[1])
			T.eq(#notices(w, "era"), 1, case[1] .. ": the notification instead")
		end
	end
end)

T.test("intro modes: switching to notification drops an unread pending decade at the next decade", function()
	local w = world(1900, EUROPE_NAMES)
	w.modParams = { era_and_region__notices = NOTICES.window }
	tickWithWindow(w)
	T.eq(slice(w).pending.decade, 1900)
	w.modParams = { era_and_region__notices = NOTICES.notification }
	w.year = 1910
	tickWithWindow(w)
	T.eq(slice(w).pending, nil)
	T.eq(#notices(w, "era"), 1)
end)

------------------------------------------------------------------------
-- the era texts (texts.lua M.decades, from the era texts' draft)
------------------------------------------------------------------------

local function isText(t)
	return type(t) == "table" and type(t.ja) == "string" and t.ja ~= "" and type(t.en) == "string" and t.en ~= ""
end

T.test("era texts: exactly the 14 decades 1900-2030, none before the first game start", function()
	local list = {}
	for d in pairs(texts.decades.europe) do list[#list + 1] = d end
	table.sort(list)
	T.eq(#list, 14)
	T.eq(list[1], 1900); T.eq(list[#list], 2030)
	for i, d in ipairs(list) do T.eq(d, 1890 + 10 * i, "every decade, 10 apart") end
	-- and nothing in F.strings for a decade before 1900
	for k in pairs(f.strings) do
		local d = tonumber(k:match("^era_[%a_]-_(%d%d%d%d)"))
		if d then T.truthy(d >= 1900 and d <= 2050, k) end
	end
	T.eq(f.strings.era_europe_1850, nil); T.eq(f.strings.era_europe_1890_title, nil)
end)

T.test("era texts: every decade has the full layout, ja and en alike", function()
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local t = texts.decades.europe[d]
		local at = tostring(d)
		T.truthy(texts.isRich(t), at)
		T.truthy(isText(t.title), at .. " title")
		T.truthy(isText(t.background), at .. " background")
		T.truthy(isText(t.button), at .. " button")
		T.truthy(#t.background.ja > 200 and #t.background.en > 200, at .. " a real narrative")
		T.truthy(type(t.impacts) == "table", at .. " impacts")
		for _, part in ipairs({ "vehicles", "systems" }) do
			local l = t.impacts[part]
			T.truthy(type(l) == "table" and type(l.ja) == "table" and type(l.en) == "table", at .. " " .. part)
			T.eq(#l.ja, #l.en, at .. " " .. part .. ": as many lines in ja as in en")
			for i = 1, #l.ja do
				T.truthy(type(l.ja[i]) == "string" and l.ja[i] ~= "" and type(l.en[i]) == "string" and l.en[i] ~= "", at .. " " .. part .. " " .. i)
			end
		end
		T.truthy(type(t.sources) == "table" and #t.sources > 0, at .. " sources")
		for i, s in ipairs(t.sources) do
			T.truthy(type(s.title) == "string" and s.title ~= "" and type(s.url) == "string" and s.url:find("^https?://"), at .. " source " .. i)
		end
		T.truthy(t.image == nil or (type(t.image) == "string" and t.image ~= ""), at .. " image")
		-- the optional texts: whose words the button quotes, the picture's credit
		local function pairOk(v) return type(v) == "table" and type(v.ja) == "string" and v.ja ~= "" and type(v.en) == "string" and v.en ~= "" end
		T.truthy(t.buttonTooltip == nil or pairOk(t.buttonTooltip), at .. " buttonTooltip")
		if t.image then T.truthy(pairOk(t.imageCredit), at .. ": a picture has its credit") end
		-- every endingExceptions sentence is in the background (a fixed text
		-- must not leave an unused exception behind)
		for _, x in ipairs(t.endingExceptions or {}) do
			T.truthy(type(x) == "string" and t.background.ja:find(x, 1, true), at .. ": exception in the background: " .. tostring(x))
		end
		-- the notice shows the background
		T.eq(texts.body(t), t.background, at)
	end
end)

T.test("era texts: no written systems line is left; the old road-based expected speed lines are gone", function()
	-- every expected speed line is made from passenger_speed_xp's table
	-- (texts.expectedLines), none is written by hand any more
	local n = 0
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local sys = texts.decades.europe[d].impacts.systems
		n = n + #sys.ja + #sys.en
	end
	T.eq(n, 0, "no hand-written systems line")
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t = texts.decadeText(r, d)
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(t.impacts.systems[lang]) do
					for _, w in ipairs({ "制限速度", "自家用車の速さ", "speed limit", "Speed limit", "型の建物", "係数", "era factor", "-era buildings" }) do
						T.eq(l:find(w, 1, true), nil, r .. " " .. d .. " " .. lang .. ": " .. w)
					end
				end
			end
		end
	end
end)

T.test("era texts: the player-facing words: vanilla, not the base game; no taglines", function()
	local function check(s, at)
		-- "the tunnel itself" (2030s) is not the game
		s = s:gsub("トンネル本体", "")
		T.eq(s:find("本体", 1, true), nil, at)
		T.eq(s:find("base game", 1, true), nil, at)
		T.eq(s:find("敵は", 1, true), nil, at); T.eq(s:find("enemy", 1, true), nil, at)
	end
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local t = texts.decades.europe[d]
		for _, lang in ipairs({ "ja", "en" }) do
			check(t.title[lang] .. t.button[lang] .. t.background[lang], d .. " " .. lang)
			for _, part in ipairs({ "vehicles", "systems" }) do
				for _, l in ipairs(t.impacts[part][lang]) do check(l, d .. " " .. part) end
			end
		end
	end
	T.truthy(table.concat(texts.decades.europe[1900].impacts.vehicles.ja, "\n"):find("バニラで最初の", 1, true))
	for _, p in ipairs(f.params) do check(p.tooltip.ja .. p.tooltip.en, p.key) end
	check(f.description.ja .. f.description.en, "description")
end)

T.test("era texts: F.strings and strings.json carry every part of every decade", function()
	local G = dofile(T.root .. "/tools/generate.lua")
	local sj = G.stringsJson({ f })
	T.eq(#T.registry.validate(f, "era_and_region"), 0)
	local function inJson(k, v, lang)
		local key = T.registry.stringKey("era_and_region", k)
		return sj:find(G.str(key) .. ": " .. G.str(v[lang]), 1, true) ~= nil
	end
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local t = texts.decades.europe[d]
		local key = texts.eraKey("europe", d)
		local want = {
			[key] = t.background, [key .. "_title"] = t.title, [key .. "_button"] = t.button,
			[key .. "_vehicles"] = texts.joinLines(t.impacts.vehicles), [key .. "_systems"] = texts.joinLines(t.impacts.systems),
		}
		for k, v in pairs(want) do
			T.eq(f.strings[k] and f.strings[k].ja, v.ja, k)
			T.eq(f.strings[k] and f.strings[k].en, v.en, k)
			T.truthy(inJson(k, v, "ja") and inJson(k, v, "en"), k .. " in strings.json")
		end
		if #t.impacts.systems.ja == 0 then T.eq(f.strings[key .. "_systems"], nil, key .. ": no empty string") end
	end
	-- a multi-line list stays one JSON string with \n inside
	T.truthy(sj:find(G.str(texts.joinLines(texts.decades.europe[1900].impacts.vehicles).ja), 1, true))
	T.truthy(G.str("a\nb") == '"a\\nb"')
end)

-- the vehicle line without its notes (" — first of its kind; story")
local function bareLine(l) return (l:gsub(" — .*$", "")) end
-- a vehicle of another decade that the region's own story tells of, listed
-- so the story's vehicle is always in the list (user, 2026-11-16), marked
-- 「（YYYY年から登場）」 / "(in service since YYYY)" by tools/era_vehicles.lua
local function storyLine(l) return l:find("年から登場）", 1, true) ~= nil or l:find("(in service since ", 1, true) ~= nil end
-- the story vehicles of other decades the regions tell of (region, decade,
-- year): a marked line anywhere else is an error
local STORY_LINES = {
	{ "europe", 1940, 1935 }, -- the Douglas DC-3, whose military version flew the Berlin airlift
	{ "japan", 2000, 1993 },  -- Toyama's city tram, the Portram's neighbour
}
local function ownLines(list)
	local out = {}
	for _, l in ipairs(list) do if not storyLine(l) then out[#out + 1] = l end end
	return out
end

T.test("era texts: North America and Japan have their own 14 decades, not Europe's", function()
	for _, r in ipairs({ "north_america", "japan" }) do
		local list = {}
		for d in pairs(texts.decades[r]) do list[#list + 1] = d end
		table.sort(list)
		T.eq(#list, 14, r)
		for i, d in ipairs(list) do T.eq(d, 1890 + 10 * i, r .. ": every decade 1900-2030") end
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t, eu = texts.decades[r][d], texts.decades.europe[d]
			local at = r .. " " .. d
			T.truthy(texts.isRich(t), at)
			for _, part in ipairs({ "title", "background", "button" }) do
				T.truthy(isText(t[part]), at .. " " .. part)
				for _, lang in ipairs({ "ja", "en" }) do
					T.truthy(t[part][lang] ~= eu[part][lang], at .. " " .. part .. " " .. lang .. ": not Europe's")
				end
			end
			T.truthy(#t.background.ja > 200 and #t.background.en > 200, at .. " a real narrative")
			-- shown as its own text, not borrowed
			local shown, from = texts.decadeText(r, d)
			T.eq(from, r, at)
			T.eq(shown.background, t.background, at)
			-- the same vanilla vehicles as Europe's list (the game has no
			-- regional vehicles); only the story notes differ
			local v = t.impacts.vehicles
			for _, lang in ipairs({ "ja", "en" }) do
				-- apart from the story vehicles of other decades
				local own, eus = ownLines(v[lang]), ownLines(eu.impacts.vehicles[lang])
				T.eq(#own, #eus, at .. " vehicles " .. lang)
				for i, l in ipairs(own) do
					T.eq(bareLine(l), bareLine(eus[i]), at .. " vehicle " .. i)
				end
			end
			T.eq(#t.impacts.systems.ja + #t.impacts.systems.en, 0, at .. ": systems lines are made, not written")
			T.truthy(#t.sources > 0, at .. " sources")
			for i, s in ipairs(t.sources) do
				T.truthy(type(s.title) == "string" and s.title ~= "" and type(s.url) == "string" and s.url:find("^https?://"), at .. " source " .. i)
			end
			-- every part reaches F.strings
			local key = texts.eraKey(r, d)
			T.eq(f.strings[key] and f.strings[key].ja, t.background.ja, key)
			T.eq(f.strings[key .. "_title"] and f.strings[key .. "_title"].en, t.title.en, key)
			T.eq(f.strings[key .. "_button"] and f.strings[key .. "_button"].ja, t.button.ja, key)
			local joined = texts.joinLines(v) -- nil: no new vehicle that decade
			T.eq(f.strings[key .. "_vehicles"] and f.strings[key .. "_vehicles"].ja, joined and joined.ja, key)
		end
	end
	-- the region's own story notes tie a vanilla vehicle to its background
	local function has(r, d, word)
		return table.concat(texts.decades[r][d].impacts.vehicles.ja, "\n"):find(word, 1, true) ~= nil
	end
	T.truthy(has("north_america", 1940, "ビッグボーイ（機関車、蒸気、130 km/h） — 時代背景のビッグボーイ"))
	T.truthy(has("japan", 1960, "新幹線0系（電車、電気、220 km/h） — 時代背景の「ひかり」の車両"))
	T.eq(has("japan", 1930, "マラード"), false, "Europe's stories stay in Europe")
	T.truthy(has("europe", 1930, "マラード"))
end)

T.test("era texts: vehicles on sale from the first game start (1900) are not listed as new", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local v = texts.decades[r][d].impacts.vehicles
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(ownLines(v[lang])) do
					local y = tonumber(l:match("^(%d%d%d%d)"))
					T.truthy(y and y >= d and y <= d + 9, r .. " " .. d .. ": " .. l)
					-- a new vehicle (not a sale end) of 1900 or before is
					-- there in every game: nothing to announce
					if not (l:find("販売終了", 1, true) or l:find("off sale", 1, true)) then
						T.truthy(y > 1900, r .. " " .. d .. ": " .. l)
					end
				end
			end
		end
		-- the 1900s keep their later arrivals (1905-1907)
		local first = texts.decades[r][1900].impacts.vehicles
		local hasObeissante = false
		for _, l in ipairs(first.ja) do if l:find("^1905年: ロベサント") then hasObeissante = true end end
		T.truthy(hasObeissante, r .. ": the 1905 L'Obéissante")
		T.eq(#first.ja, #first.en, r)
	end
	-- the 1910s on are fixed by length and checksum of Europe's whole text
	-- (last changed 2026-11-24: the Votrans Towboat Cargo shown as bulk
	-- (ばら積み 260 / 260 bulk), the generator's word for bulk_only; before,
	-- the same day: ship roles by the speed in port, ship_rework:
	-- the fishing boats carry four times as much, and the Zoroaster, the
	-- Sydfart and the Votrans Towboat Tanker go off sale in 1935, 1950 and
	-- 1996; before, 2026-11-23: the Terra Nova sold to 1990, ship_rework
	-- stage 2, so its off-sale line moves from 1975 to 1990; before, the
	-- same day: AoM's own ships' approved names, 小型連絡船 /
	-- Small Ferry and Motor Launch; before, the same day: every vehicle's
	-- capacity as the store shows it, a quarter of the .mdl's, as the ships'
	-- already were (orchestrator: a 4x difference is a number error);
	-- before, the same day: AoM's own ships named by the mod's strings;
	-- before, the same day: the planing launch from 1930 and the small
	-- ferry's sale end in 1960, ship_rework stage 2; before, the same
	-- day: ships' numbers from ship_rework's table and as the game shows
	-- them, D-20261123-23; before, 2026-11-19: the lists name trams トラム,
	-- D-20261119-09);
	-- the other regions match Europe's apart from story notes, checked above
	local parts = {}
	for d = 1910, texts.LAST_DECADE, 10 do
		for _, lang in ipairs({ "ja", "en" }) do parts[#parts + 1] = table.concat(texts.decades.europe[d].impacts.vehicles[lang], "\n") end
	end
	local all, h = table.concat(parts, "\n"), 0
	for i = 1, #all do h = (h * 31 + all:byte(i)) % 2147483647 end
	T.eq(#all, 38187, "length of the 1910s-2030s lists")
	-- the marked story lines: only the listed ones, the mark's year is the
	-- line's, outside the decade, at the same place in ja and en
	local allowed, seen = {}, {}
	for _, x in ipairs(STORY_LINES) do allowed[x[1] .. x[2]] = x[3] end
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local v = texts.decades[r][d].impacts.vehicles
			for i, l in ipairs(v.ja) do
				local en = v.en[i] or ""
				T.eq(storyLine(l), storyLine(en), r .. " " .. d .. " line " .. i .. ": marked in both languages")
				if storyLine(l) then
					local y = tonumber(l:match("^(%d%d%d%d)"))
					T.eq(tonumber(l:match("（(%d%d%d%d)年から登場）")), y, r .. " " .. d .. ": the mark's year is the line's")
					T.eq(tonumber(en:match("%(in service since (%d%d%d%d)%)")), y, r .. " " .. d .. ": the same year in English")
					T.truthy(y and (y < d or y > d + 9), r .. " " .. d .. ": a marked vehicle is of another decade")
					T.eq(allowed[r .. d], y, r .. " " .. d .. ": a listed story vehicle")
					seen[r .. d] = true
				end
			end
		end
	end
	for k in pairs(allowed) do T.truthy(seen[k], k .. ": its story vehicle is listed") end
	T.eq(h, 414859311, "checksum of the 1910s-2030s lists")
end)

T.test("era texts: the style rules for every region (past tense only in the background, banned words)", function()
	-- Japanese sentences of a background end in でした / ました; a 。
	-- inside a quote 「…」 is the quoted speaker's, not the narrator's
	-- exc: sentences the draft allows another ending (endingExceptions)
	local function sentencesOk(s, at, exc)
		local allowed = {}
		for _, x in ipairs(exc or {}) do allowed[x] = true end
		local depth, i, start = 0, 1, 1
		while i <= #s do
			local ch = s:sub(i, i + 2)
			if ch == "「" then depth = depth + 1; i = i + 3
			elseif ch == "」" then depth = depth - 1; i = i + 3
			elseif ch == "。" then
				if depth == 0 then
					local tail = s:sub(math.max(1, i - 9), i - 1)
					local sentence = s:sub(start, i + 2)
					T.truthy(tail == "でした" or tail == "ました" or allowed[sentence], at .. ": ..." .. s:sub(math.max(1, i - 30), i + 2))
					start = i + 3
				end
				i = i + 3
			else i = i + 1 end
		end
		T.eq(depth, 0, at .. ": quotes closed")
	end
	local banned = { "本体", "base game", "敵は", "enemy", "とされます", "とされ、", "1850年代", "1890年代" }
	local function clean(s, at)
		s = s:gsub("トンネル本体", "") -- "the tunnel itself" (Europe 2030s) is not the game
		-- North America 1970's button quotes Walt Kelly's Earth Day poster
		-- (1970); "enemy" is banned as a tagline of ours, not in that quote
		if at == "north_america 1970 en" then s = s:gsub("We have met the enemy and he is us", "") end
		-- 落とされ ("was dropped", Japan 1940s) is a verb, not the hedge とされ
		if at == "japan 1940 ja" then s = s:gsub("落とされ", "") end
		for _, w in ipairs(banned) do T.eq(s:find(w, 1, true), nil, at .. ": " .. w) end
	end
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t = texts.decades[r][d]
			local at = r .. " " .. d
			sentencesOk(t.background.ja, at, t.endingExceptions)
			T.truthy(t.background.ja:find("。$"), at .. ": ends a sentence")
			for _, lang in ipairs({ "ja", "en" }) do
				clean(t.title[lang] .. "\n" .. t.button[lang] .. "\n" .. t.background[lang], at .. " " .. lang)
				local short = { t.title[lang], t.button[lang] }
				for _, l in ipairs(t.impacts.vehicles[lang]) do short[#short + 1] = l; clean(l, at .. " vehicles") end
				for _, l in ipairs(short) do
					T.eq(l:find("でした。", 1, true), nil, at .. ": not in " .. l)
					T.eq(l:find("ました。", 1, true), nil, at .. ": not in " .. l)
					-- nor as the ending without the full stop
					T.eq(l:find("でした[！。]?$"), nil, at .. ": not at the end of " .. l)
					T.eq(l:find("ました[！。]?$"), nil, at .. ": not at the end of " .. l)
				end
			end
			-- the English texts carry no Japanese punctuation
			T.eq(t.background.en:find("。", 1, true), nil, at)
			T.eq(t.title.en:find("（", 1, true), nil, at)
			-- (the 「（見通し）」 / "(Outlook)" opening of the 2030s was dropped
			-- 2026-11-16; the titles say 見通し where it fits)
		end
	end
end)

------------------------------------------------------------------------
-- the expected speed lines (texts.expectedLines, from passenger_speed_xp)
------------------------------------------------------------------------

local psxModel = require "hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"

-- the decades in which class switches for r (texts.expectedChanges)
local function switchDecades(r, class)
	local out = {}
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		for _, c in ipairs(texts.expectedChanges(r, d)) do
			if c.class == class then out[#out + 1] = d end
		end
	end
	return table.concat(out, ",")
end

local function capDecades(r, class)
	local out = {}
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		for _, c in ipairs(texts.expectedChanges(r, d)) do
			if c.class == class and c.cap then out[#out + 1] = d end
		end
	end
	return table.concat(out, ",")
end

-- the expected speed lines alone (emissions = false: vehicle_emissions'
-- step lines have tests of their own)
local function systemsOf(r, d, lang)
	return table.concat(texts.decadeText(r, d, { emissions = false }).impacts.systems[lang], "\n")
end

T.test("expected lines: only in decades whose value differs from the decade before, per class", function()
	T.eq(switchDecades("europe", "intercity"), "1900,1910,1920,1930,1940,1950,1960,1970,1980")
	-- in town is not stated any more (D-20261126-04: not rated)
	T.eq(switchDecades("europe", "town"), "")
	T.eq(switchDecades("north_america", "intercity"), "1900,1910,1920,1930,1940,1950,1960,1970")
	T.eq(switchDecades("north_america", "town"), "")
	T.eq(switchDecades("japan", "intercity"), "1900,1910,1920,1930,1940,1950,1960,1970,1980,1990")
	T.eq(switchDecades("japan", "town"), "")
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, lang in ipairs({ "ja", "en" }) do
				local sys = systemsOf(r, d, lang)
				T.eq(sys:find("市内の期待速度", 1, true), nil, r .. " " .. d)
				T.eq(sys:find("Expected speed in town", 1, true), nil, r .. " " .. d)
			end
		end
	end
	-- what the window shows: Europe 1970 between towns only, nothing from 1990
	T.truthy(systemsOf("europe", 1970, "ja"):find("市外の期待速度 10.4 → 12.8km/h", 1, true))
	T.eq(systemsOf("europe", 1970, "ja"):find("市内の期待速度", 1, true), nil)
	for d = 1990, texts.LAST_DECADE, 10 do
		for _, lang in ipairs({ "ja", "en" }) do T.eq(systemsOf("europe", d, lang), "", d .. " " .. lang) end
	end
	-- the first decade has no decade before: its starting values, no arrow
	local first = systemsOf("europe", 1900, "ja")
	T.truthy(first:find("市外の期待速度 2.4km/h", 1, true), first)
	T.eq(first:find("市内の期待速度", 1, true), nil, first)
	T.eq(first:find("→", 1, true), nil)
	-- no line explaining the bonus (N19: "Getting started" has it)
	T.eq(first:find("ボーナス", 1, true), nil, "no start line")
	-- a later switch adds no "the bonus is lost" line: the bonus moves with
	-- the ratio, and the loss D-20261116-29 meant is the motorway cap's
	-- (cap.intercity). No decade, region or language says it.
	T.eq(texts.expected.raised, nil)
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, lang in ipairs({ "ja", "en" }) do
				local sys = systemsOf(r, d, lang)
				for _, bad in ipairs({ "外れます", "上乗せが外れ", "lose the speed bonus", "loses the speed bonus" }) do
					T.eq(sys:find(bad, 1, true), nil, r .. " " .. d .. " " .. lang .. ": " .. bad)
				end
			end
		end
	end
	T.eq(systemsOf("europe", 1910, "ja"):find("上乗せ", 1, true), nil)
end)

T.test("expected lines: between towns only, no trace of in town in any region, decade or language (D-20261126-04)", function()
	-- the texts hold no in-town pieces any more
	T.eq(texts.expected.label.town, nil)
	T.eq(texts.expected.cap.town, nil)
	for r, byDecade in pairs(texts.expected.reasons) do
		for d, byClass in pairs(byDecade) do
			for class in pairs(byClass) do T.eq(class, "intercity", r .. " " .. d) end
		end
	end
	for k in pairs(texts.runtimeStrings()) do
		T.eq(k:find("_town", 1, true), nil, "run-time key " .. k)
	end
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local ja, en = systemsOf(r, d, "ja"), systemsOf(r, d, "en")
			local where = r .. " " .. d
			for _, w in ipairs({ "市内", "町の中" }) do T.eq(ja:find(w, 1, true), nil, where .. " ja: " .. w) end
			for _, w in ipairs({ "in town", "within a town", "within one town" }) do T.eq(en:lower():find(w, 1, true), nil, where .. " en: " .. w) end
		end
	end
end)

T.test("expected lines: the 1900s have no start line explaining the bonus (N19, the values only)", function()
	T.eq(texts.expected.start, nil)
	for _, r in ipairs(region.REGIONS) do
		T.eq(systemsOf(r, texts.FIRST_DECADE, "ja"):find("ボーナス", 1, true), nil, r .. " ja")
		T.eq(systemsOf(r, texts.FIRST_DECADE, "en"):find("experience", 1, true), nil, r .. " en")
	end
end)

T.test("expected lines: the cap is told once, in a different decade per region", function()
	T.eq(capDecades("north_america", "intercity"), "1970")
	T.eq(capDecades("europe", "intercity"), "1980")
	T.eq(capDecades("japan", "intercity"), "1990")
	T.eq(capDecades("north_america", "town"), "")
	T.eq(capDecades("europe", "town"), "")
	T.eq(capDecades("japan", "town"), "")
	for _, r in ipairs(region.REGIONS) do
		for _, lang in ipairs({ "ja", "en" }) do
			for _, class in ipairs(texts.EXPECTED_CLASSES) do
				local cap = texts.expected.cap[class]
				local n = 0
				for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
					local said = lang == "ja" and texts.sentences(cap[lang]) or cap[lang]
					local _, k = systemsOf(r, d, lang):gsub(said:gsub("%p", "%%%0"), "")
					n = n + k
				end
				T.eq(n, 1, r .. " " .. class .. " " .. lang .. ": once")
			end
		end
	end
	-- the decade before the cap does not say it
	T.eq(systemsOf("europe", 1970, "ja"):find("これ以上上がりません", 1, true), nil)
end)

T.test("expected lines: the motorway decade says motorways are commonplace and the value stops (ja/en, N21)", function()
	for r, d in pairs({ north_america = 1970, europe = 1980, japan = 1990 }) do
		local ja, en = systemsOf(r, d, "ja"), systemsOf(r, d, "en")
		T.truthy(ja:find("市外の期待速度 [%d.]+ → 15.0km/h： 高速道路が当たり前に。市外の期待速度はこれ以上上がりません。"), r .. " " .. ja)
		T.eq(ja:find("失望", 1, true), nil, r .. " " .. ja)
		T.truthy(en:find("Motorways are now commonplace.", 1, true) and not en:find("disappointed", 1, true), r .. " " .. en)
		T.truthy(ja:find("これ以上上がりません", 1, true) and en:find("rises no further", 1, true), r)
		-- not the decade before
		T.eq(systemsOf(r, d - 10, "ja"):find("失望", 1, true), nil, r .. " " .. (d - 10))
	end
	-- the town cap (its own reason: nobody needs fast travel within a
	-- town) is not said any more: in town is not stated (D-20261126-04)
	T.eq(systemsOf("japan", 1970, "ja"):find("町の中を速く移動するニーズはありません", 1, true), nil)
	T.eq(systemsOf("japan", 1970, "en"):find("no call for fast travel within a town", 1, true), nil)
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			T.eq(systemsOf(r, d, "ja"):find("町道で頭打ち", 1, true), nil, r .. " " .. d)
			T.eq(systemsOf(r, d, "en"):find("capped by its streets", 1, true), nil, r .. " " .. d)
		end
	end
end)

T.test("expected lines: the numbers are the table's, and follow a changed table", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, c in ipairs(texts.expectedChanges(r, d)) do
				T.eq(c.to, psxModel.expectedFor(d, r)[c.class .. "Kmh"], r .. " " .. d .. " " .. c.class)
				if d > texts.FIRST_DECADE then T.eq(c.from, psxModel.expectedFor(d - 10, r)[c.class .. "Kmh"]) end
			end
		end
	end
	T.truthy(systemsOf("japan", 1980, "en"):find("Expected speed between towns 10.4 → 12.8km/h", 1, true))
	-- another table: the lines change with it, nothing in the texts to edit
	local saved = psxModel.TABLE
	local ok, err = pcall(function()
		local rows = {}
		for d = 1900, 2050, 10 do rows[d] = { town = 2.0, intercity = d < 1930 and 3.0 or 9.5 } end
		psxModel.TABLE = { europe = rows }
		T.eq(switchDecades("europe", "town"), "")
		T.eq(switchDecades("europe", "intercity"), "1900,1930")
		T.eq(capDecades("europe", "intercity"), "1930")
		T.truthy(systemsOf("europe", 1930, "ja"):find("市外の期待速度 3.0 → 9.5km/h", 1, true), systemsOf("europe", 1930, "ja"))
		T.truthy(systemsOf("europe", 1930, "ja"):find("これ以上上がりません", 1, true), "the cap follows the table")
		T.eq(systemsOf("europe", 1980, "ja"), "", "the old cap decade is quiet")
	end)
	psxModel.TABLE = saved
	T.truthy(ok, err)
end)

T.test("expected lines: by the region asked for, also in a borrowed text; the written entry stays unchanged", function()
	-- Japan's own 1910s, then the same decade borrowed from Europe
	local own, ownFrom = texts.decadeText("japan", 1910)
	T.eq(ownFrom, "japan")
	T.truthy(table.concat(own.impacts.systems.ja, "\n"):find("市外の期待速度 2.4 → 2.6km/h", 1, true))
	T.eq(#texts.decades.japan[1910].impacts.systems.ja, 0, "Japan's entry stays unchanged too")
	local t, from
	withoutDecade("japan", 1910, function() t, from = texts.decadeText("japan", 1910) end)
	T.eq(from, "europe")
	local ja = table.concat(t.impacts.systems.ja, "\n")
	T.truthy(ja:find("市外の期待速度 2.4 → 2.6km/h", 1, true), ja)
	T.truthy(ja:find("車はまだほとんど見かけない", 1, true), "Japan's reason")
	T.truthy(systemsOf("north_america", 1910, "ja"):find("2.4 → 3.1km/h", 1, true))
	T.eq(#texts.decades.europe[1910].impacts.systems.ja, 0, "the copy, not the entry, got the lines")
	T.eq(t.background, texts.decades.europe[1910].background, "the rest is the entry's")
	-- unknown or no region: Europe's numbers; no decade: nothing
	T.truthy(systemsOf("mars", 1910, "ja"):find("2.4 → 2.9km/h", 1, true))
	T.eq(#texts.expectedLines(nil, nil).ja, 0)
	T.eq(#texts.expectedChanges("europe", "x"), 0)
	T.truthy(texts.expectedLines(nil, 1910).ja[1]:find("2.4 → 2.9km/h", 1, true))
	-- a decade past the table reads the last one (no switch)
	T.eq(#texts.expectedLines("japan", 2090).ja, 0)
	-- the passenger_speed_xp region in use does not leak in
	local before = psxModel.region
	psxModel.useRegion("japan")
	T.truthy(texts.expectedLines("europe", 1910).ja[1]:find("2.4 → 2.9km/h", 1, true))
	psxModel.region = before
	-- the lines are made at run time: no systems text in F.strings / strings.json
	for k in pairs(f.strings) do T.eq(k:find("_systems$"), nil, k) end
	-- ja and en line up
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local l = texts.expectedLines(r, d)
			T.eq(#l.ja, #l.en, r .. " " .. d)
		end
	end
end)

T.test("expected lines: the AoM window and the notification show the region's lines", function()
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local function tr(_, _, fb, lang) return type(fb) == "table" and (fb[lang or "ja"] or fb.en) or tostring(fb) end
	local e = view.entry(1990, { region = "japan" }, "ja", function(_, _, fb) return tr(nil, nil, fb, "ja") end, texts, region, 1000)
	local all = table.concat(e.systems, "\n")
	T.truthy(all:find("市外の期待速度 12.8 → 15.0km/h", 1, true), all)
	T.truthy(not all:find("・", 1, true), "the system lines carry no bullet (D-20261118-14)")
	T.truthy(all:find("高速道路が当たり前に。", 1, true))
	local eu = view.entry(1990, { region = "europe" }, "ja", function(_, _, fb) return tr(nil, nil, fb, "ja") end, texts, region, 1000, { emissions = false })
	T.eq(#eu.systems, 0, "Europe has no switch in 1990 (without the vehicle emission lines)")
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local n = build({ kind = "era", region = "north_america", decade = 1970, emissions = false }, "en").description
	T.truthy(n:find("\n\nExpected speed between towns 12.5 → 15.0km/h", 1, true), n)
	T.truthy(n:find("Motorways are now commonplace.", 1, true))
	local quiet = build({ kind = "era", region = "north_america", decade = 1980, emissions = false }, "en").description
	T.eq(quiet, texts.decades.north_america[1980].background.en, "no switch, no lines, not borrowed")
	-- a borrowed decade: Europe's text, then the borrowed note after a space
	withoutDecade("north_america", 1980, function()
		T.eq(build({ kind = "era", region = "north_america", decade = 1980, emissions = false }, "en").description,
			texts.decades.europe[1980].background.en .. " " ..
			texts.fill(texts.borrowed.en, region.NAMES.north_america.en, region.NAMES.europe.en), "no switch, no lines, borrowed")
	end)
end)

T.test("expected lines: the player-facing words (vanilla; no taglines); km/h; short system text", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(texts.expectedLines(r, d)[lang]) do
					for _, w in ipairs({ "本体", "base game", "家から目的地まで", "敵は", "enemy", "でした。", "ました。" }) do
						T.eq(l:find(w, 1, true), nil, r .. " " .. d .. ": " .. w)
					end
					if l:find("期待速度 ", 1, true) or l:find("Expected speed ", 1, true) then T.truthy(l:find("%dkm/h"), l) end
				end
			end
		end
	end
end)

-- regression (1980s popup, in game 2026-11-16): the game wraps at spaces
-- only and cuts a run too long for the line anywhere, so "15.0 km/h：高速
-- 道路が…前提に。公共交通に…" gave a line starting "km/h：" and one
-- starting "。". The unit stays on its number, no run starts with
-- punctuation or a unit, and each sentence is short. Since the window
-- wraps with the game's textAutoWrap (aom_window), 。 has no space after
-- it: that space showed as a gap mid-text.
T.test("expected lines: wrap-friendly (unit on its number, short sentences, no space after 。)", function()
	local function chars(s) local _, n = s:gsub("[^\128-\191]", "") return n end
	local MAX_SENTENCE = 24 -- full-width characters; the 1980s popup held 31 a line, kept clear of it
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(texts.expectedLines(r, d)[lang]) do
					T.eq(l:find("%d km/h"), nil, "unit apart from its number: " .. l)
					for run in l:gmatch("%S+") do
						for _, bad in ipairs({ "。", "、", "：", "km/h" }) do
							T.truthy(run:sub(1, #bad) ~= bad, r .. " " .. d .. " run starts with " .. bad .. ": " .. l)
						end
					end
					if lang == "ja" then
						T.eq(l:find("。%s"), nil, "a space after 。: " .. l)
						local tail = l:match("：%s*(.*)$") or l
						for sentence in tail:gmatch("[^。]+") do
							T.truthy(chars(sentence) <= MAX_SENTENCE, r .. " " .. d .. " sentence of " .. chars(sentence) .. ": " .. sentence)
						end
					end
				end
			end
		end
	end
	-- the line of the screenshot
	local eu = texts.expectedLines("europe", 1980).ja
	T.eq(eu[#eu], "市外の期待速度 12.8 → 15.0km/h： 高速道路が当たり前に。市外の期待速度はこれ以上上がりません。")
	local jp = table.concat(texts.expectedLines("japan", 1990).ja, "\n")
	T.truthy(jp:find("15.0km/h： 高速道路が当たり前に。市外の期待速度", 1, true), jp)
	T.eq(texts.sentences("a。b。 c。 "), "a。b。c。")
end)

T.test("expected lines: not in the notification while passenger_speed_xp is off or absent", function()
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local bg = texts.decades.europe[1910].background.en
	T.eq(build({ kind = "era", region = "europe", decade = 1910, speeds = false }, "en").description, bg)
	T.truthy(build({ kind = "era", region = "europe", decade = 1910, speeds = true }, "en").description:find("Expected speed", 1, true))
	-- the game script sets the field from passenger_speed_xp's switch
	local function sent(params)
		local w = world(1910, EUROPE_NAMES)
		w.modParams = params
		tick(w)
		return notices(w, "era")[1]
	end
	-- not in the index of this test's script: absent
	T.eq(sent({ era_and_region__notices = NOTICES.notification }).speeds, false)
	local w = world(1910, EUROPE_NAMES)
	w.modParams = { era_and_region__notices = NOTICES.notification }
	logic.resetCache()
	T.gameScript({ f, T.feature("passenger_speed_xp") }, w).update(nil, w.state, 1)
	T.eq(notices(w, "era")[1].speeds, true, "on")
	local o = world(1910, EUROPE_NAMES)
	o.modParams = { era_and_region__notices = NOTICES.notification, passenger_speed_xp = 1 }
	logic.resetCache()
	T.gameScript({ f, T.feature("passenger_speed_xp") }, o).update(nil, o.state, 1)
	T.eq(notices(o, "era")[1].speeds, false, "off")
end)

T.test("region switch wording: the expected speed changes from next month, only the pollution rating moves over years", function()
	-- passenger_speed_xp reads the new region at once (a mid-game switch
	-- is not cared for beyond that), exposure_pollution_rating blends
	local build = T.mock.useFn("hummer_age_of_mobility::/features/era_and_region/notice.script@build")
	local ja = build({ kind = "change", from = "europe", to = "japan", year = 1923, years = 5 }, "ja").description
	T.truthy(ja:find("期待速度は次の月から新しい文化圏の値になります", 1, true), ja)
	T.truthy(ja:find("公害の評価は1923年から5年かけて新しい文化圏へ移ります", 1, true), ja)
	T.eq(ja:find("少しずつ", 1, true), nil)
	local en = build({ kind = "change", from = "europe", to = "japan", year = 1923, years = 5 }, "en").description
	T.truthy(en:find("expected speed takes the new cultural region's values from next month", 1, true), en)
	T.truthy(en:find("pollution rating moves to the new cultural region over 5 years from 1923", 1, true), en)
	-- the setting's tooltip: a change mid-game is not supported, so not
	-- told there (D-20261126-16); the notice above is for whoever does it
	local tip
	for _, p in ipairs(f.params) do if p.key == "region" then tip = p.tooltip end end
	T.eq(tip.ja, "「自動」にすると、マップの町の名前のリストから決める。")
	T.eq(tip.en, "Auto follows the map's name list (where town names come from).")
	for _, p in ipairs(f.params) do
		if p.key == "notices" then
			T.eq(p.tooltip.ja:find("設定を変えたときの通知", 1, true), nil)
			T.eq(p.tooltip.en:find("setting change announced", 1, true), nil)
		end
	end
	-- the AoM window's words for a switch under way are gone (N9: a
	-- mid-game change is not supported, D-20261126-16)
	local tabs = require "hummer_age_of_mobility::/features/aom_window/tabs.lua"
	T.eq(tabs.UI.region_moving, nil); T.eq(tabs.UI.region_moving_name, nil)
end)

-- Integration (third integration branch): vehicle_emissions, passenger_speed_xp and
-- express_fare each add run-time lines to a written decade. Their branches
-- each added a 4th argument to decadeText with a different meaning, so the
-- lines are now asked for by name ({ speeds, emissions, express }); a mixed
-- up position would show or drop one feature's lines without a word. Every
-- on/off mix must give exactly that feature's lines, in the order emission,
-- expected speed, express, in the window, the popup and the notification.
-- a factor as older notices carried (express = a number, expressCoef):
-- since D-20261201-12 it must change nothing
local COEF = 1
local function threeLineDecade()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			if #texts.emissionLines(r, d).ja > 0 and #texts.expectedLines(r, d).ja > 0
				and #texts.expressLines(r, d).ja > 0 then
				return r, d
			end
		end
	end
end

local function expectedMix(r, d, sp, em, ex, lang)
	local want = {}
	local function add(l) for _, x in ipairs(l[lang]) do want[#want + 1] = x end end
	if em then add(texts.emissionLines(r, d)) end
	if sp then add(texts.expectedLines(r, d)) end
	if ex then add(texts.expressLines(r, d)) end
	return want
end

T.test("run-time era lines: every on/off mix of emissions, expected speeds and express gives exactly their lines", function()
	local r, d = threeLineDecade()
	T.truthy(r, "some region and decade has all three kinds of line")
	local written = #(texts.decades[r][d].impacts and texts.decades[r][d].impacts.systems
		and texts.decades[r][d].impacts.systems.ja or {})
	for _, sp in ipairs({ true, false }) do
		for _, em in ipairs({ true, false }) do
			for _, ex in ipairs({ true, false }) do
				local tag = r .. " " .. d .. " speeds=" .. tostring(sp) .. " emissions=" .. tostring(em) .. " express=" .. tostring(ex)
				local show = { speeds = sp, emissions = em, express = ex and COEF or false }
				for _, lang in ipairs({ "ja", "en" }) do
					local want = expectedMix(r, d, sp, em, ex, lang)
					T.eq(table.concat(texts.runtimeLines(r, d, show)[lang], "\n"), table.concat(want, "\n"), tag .. " " .. lang)
					local sys = texts.decadeText(r, d, show).impacts.systems[lang]
					local tail = {}
					for i = written + 1, #sys do tail[#tail + 1] = sys[i] end
					T.eq(table.concat(tail, "\n"), table.concat(want, "\n"), "decadeText " .. tag .. " " .. lang)
				end
			end
		end
	end
	-- the defaults: emission and expected speed lines shown, express not
	-- (an old caller or notice knows nothing of express_fare)
	T.eq(table.concat(texts.runtimeLines(r, d, nil).ja, "\n"), table.concat(expectedMix(r, d, true, true, false, "ja"), "\n"))
	T.eq(table.concat(texts.runtimeLines(r, d, {}).ja, "\n"), table.concat(expectedMix(r, d, true, true, false, "ja"), "\n"))
	-- express = true: the factor as set (the default when no setting)
	T.eq(table.concat(texts.runtimeLines(r, d, { express = true }).ja, "\n"),
		table.concat(expectedMix(r, d, true, true, false, "ja"), "\n") .. "\n" .. table.concat(texts.expressLines(r, d).ja, "\n"))
end)

-- Integration (sixth integration branch): the sensitivity branch added the
-- sensitivity / control lines, the subsidy branch the subsidy line, each to the same show table. With every
-- feature on, every region and decade gives exactly the seven kinds in the
-- order emission, sensitivity, control, expected speed, express, subsidy,
-- in runtimeLines and at the end of decadeText's systems lines.
T.test("run-time era lines: all seven kinds on, 3 regions x every decade, in order (inflation last)", function()
	-- seventh integration branch: the inflation line (the save's first introduction) comes
	-- after them all, last
	local show = { speeds = true, emissions = true, sensitivity = true, controls = true, express = COEF, subsidy = true, inflation = 3 }
	local seenSens, seenSub = false, false
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			for _, lang in ipairs({ "ja", "en" }) do
				local want = {}
				local function add(l) for _, x in ipairs(l[lang]) do want[#want + 1] = x end end
				add(texts.emissionLines(r, d)); add(texts.sensitivityLines(r, d)); add(texts.controlLines(d))
				add(texts.expectedLines(r, d)); add(texts.expressLines(r, d)); add(texts.subsidyLines(r, d))
				add(texts.inflationLines(3))
				if #texts.sensitivityLines(r, d)[lang] > 0 then seenSens = true end
				if #texts.subsidyLines(r, d)[lang] > 0 then seenSub = true end
				local tag = r .. " " .. d .. " " .. lang
				T.eq(table.concat(texts.runtimeLines(r, d, show)[lang], "\n"), table.concat(want, "\n"), tag)
				local entry = texts.decades[r] and texts.decades[r][d]
				local written = #(entry and entry.impacts and entry.impacts.systems and entry.impacts.systems[lang] or {})
				local t = texts.decadeText(r, d, show)
				local sys = t and t.impacts and t.impacts.systems and t.impacts.systems[lang] or {}
				local tail = {}
				for i = written + 1, #sys do tail[#tail + 1] = sys[i] end
				T.eq(table.concat(tail, "\n"), table.concat(want, "\n"), "decadeText " .. tag)
			end
		end
	end
	T.truthy(seenSens and seenSub, "both features have lines somewhere")
end)

-- the same through the places the two branches met: the popup's show
-- (view.popup), the notice's text (notice.build) and the game script's
-- notice (logic.checkDecade's notify), every feature on
T.test("run-time era lines: popup, notice and the game script's notice carry all seven kinds, in order", T.unhiding("transit_subsidy", function()
	-- a decade with both new kinds of line (sensitivity and subsidy)
	local r, d
	for _, rr in ipairs(region.REGIONS) do
		for dd = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			if not r and #texts.sensitivityLines(rr, dd).ja > 0 and #texts.subsidyLines(rr, dd).ja > 0
				and #texts.expectedLines(rr, dd).ja > 0 then r, d = rr, dd end
		end
	end
	T.truthy(r, "a decade with sensitivity and subsidy lines")
	-- first: the save's first introduction (the express line without its
	-- arrow, D-20261201-12)
	local function want(lang, bullet, first)
		local out = {}
		local function add(l) for _, x in ipairs(l[lang]) do out[#out + 1] = (bullet or "") .. x end end
		add(texts.emissionLines(r, d)); add(texts.sensitivityLines(r, d)); add(texts.controlLines(d))
		add(texts.expectedLines(r, d)); add(texts.expressLines(r, d, first == true)); add(texts.subsidyLines(r, d))
		add(texts.inflationLines(3))
		return table.concat(out, "\n")
	end
	local build = T.mock.useFn(NOTICE .. "@build")
	local desc = build({ kind = "era", region = r, decade = d, speeds = true, emissions = true, sensitivity = true,
		controls = true, express = true, expressCoef = COEF, subsidy = 1, inflation = 3 }, "en").description
	T.truthy(desc:find(want("en"), 1, true), "notice: all seven, in order")
	T.eq(desc:sub(-#want("en")), want("en"), "notice: they end it, the inflation line last")
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local p = view.popup({
		lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
		isOn = function() return true end,
		-- the save's first introduction: the decade its record was made in
		era = { region = r, recordedYear = d }, texts = texts, region = region, decade = d, expressCoef = COEF,
		inflation = { level = 3 },
	})
	local all = {}
	for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
	-- the popup's system lines carry no bullet (D-20261118-14): rows spaced instead
	T.truthy(table.concat(all, "\n"):find(want("ja", nil, true), 1, true), "popup: all seven, in order")
	T.truthy(not table.concat(all, "\n"):find("・" .. texts.inflationLines(3).ja[1], 1, true), "popup: no bullet")
	-- the game script: every feature on marks all of them in its notice
	local w = T.mock.world()
	w.year = 1970
	w.configDict = { nameList = "::/names/europe/europe.names" }
	-- (transit_subsidy is off and hidden, D-20261126-21: switched on as a
	-- param would, to see the plumbing)
	w.modParams = { era_and_region__notices = 4, transit_subsidy = 2 }
	w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
	logic.resetCache()
	T.worker({ "era_and_region", "passenger_speed_xp", "vehicle_emissions", "express_fare", "exposure_pollution_rating",
		"industry_upgrades", "emission_factors", "transit_subsidy", "price_index" }, w).update(nil, w.state, 1)
	local params
	for _, c in ipairs(w.sent) do
		if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then params = c.p.params end
	end
	T.truthy(params, "a notice was sent")
	T.eq(params.speeds, true); T.eq(params.emissions, true); T.eq(params.express, true)
	T.eq(params.sensitivity, true); T.eq(params.controls, true)
	T.eq(type(params.subsidy), "number", "subsidy marked with its factor (the notice reads a number)")
	T.eq(type(params.inflation), "number", "the save's first introduction carries the inflation level")
end))

T.test("run-time era lines: the notification and the popup follow each feature's on/off", function()
	local r, d = threeLineDecade()
	local build = T.mock.useFn(NOTICE .. "@build")
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	for _, sp in ipairs({ true, false }) do
		for _, em in ipairs({ true, false }) do
			for _, ex in ipairs({ true, false }) do
				local tag = r .. " " .. d .. " speeds=" .. tostring(sp) .. " emissions=" .. tostring(em) .. " express=" .. tostring(ex)
				local desc = build({ kind = "era", region = r, decade = d, speeds = sp, emissions = em,
					express = ex, expressCoef = ex and COEF or nil }, "en").description
				local want = expectedMix(r, d, sp, em, ex, "en")
				for _, l in ipairs(expectedMix(r, d, true, true, true, "en")) do
					local should = false
					for _, w in ipairs(want) do if w == l then should = true end end
					T.eq(desc:find(l, 1, true) ~= nil, should, "notice " .. tag .. ": " .. l)
				end
				if #want > 0 then T.truthy(desc:find("\n\n" .. table.concat(want, "\n"), 1, true), "notice in order " .. tag) end
				local on = { passenger_speed_xp = sp, vehicle_emissions = em, express_fare = ex }
				local p = view.popup({
					lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
					isOn = function(id)
						if on[id] ~= nil then return on[id] end
						return id == "era_and_region" or id == "aom_window"
					end,
					era = { region = r }, texts = texts, region = region, decade = d, expressCoef = COEF,
				})
				local all = {}
				for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
				all = table.concat(all, "\n")
				for _, l in ipairs(expectedMix(r, d, true, true, true, "ja")) do
					local should = false
					for _, w in ipairs(expectedMix(r, d, sp, em, ex, "ja")) do if w == l then should = true end end
					T.eq(all:find(l, 1, true) ~= nil, should, "popup " .. tag .. ": " .. l)
				end
			end
		end
	end
end)

T.test("run-time era lines: the game script's era notice marks all three features' on/off", function()
	local NOTIFICATION = 4
	local function sent(params)
		local w = T.mock.world()
		w.year = 1980
		w.configDict = { nameList = "::/names/europe/europe.names" }
		w.modParams = params
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		T.worker({ "era_and_region", "passenger_speed_xp", "vehicle_emissions", "express_fare" }, w).update(nil, w.state, 1)
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then return c.p.params end
		end
		return nil
	end
	local all = sent({ era_and_region__notices = NOTIFICATION })
	T.truthy(all, "a notice was sent")
	T.eq(all.speeds, true); T.eq(all.emissions, true); T.eq(all.express, true)
	T.eq(all.expressCoef, nil, "no factor sent along (D-20261201-12)")
	local off = { passenger_speed_xp = "speeds", vehicle_emissions = "emissions", express_fare = "express" }
	for id, field in pairs(off) do
		local p = sent({ era_and_region__notices = NOTIFICATION, [id] = 1 })
		for id2, field2 in pairs(off) do
			T.eq(p[field2], id2 ~= id, id .. " off: " .. field2)
		end
	end
end)

T.test("run-time era lines: every kind wrap-friendly (no space after 。 or 、, the unit on its number)", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local all = texts.runtimeLines(r, d, { express = COEF })
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(all[lang]) do
					T.eq(l:find("%d km/h"), nil, "unit apart from its number: " .. l)
					for run in l:gmatch("%S+") do
						for _, bad in ipairs({ "。", "、", "：", "km/h" }) do
							T.truthy(run:sub(1, #bad) ~= bad, r .. " " .. d .. " run starts with " .. bad .. ": " .. l)
						end
					end
					if lang == "ja" then T.eq(l:find("[。、]%s"), nil, "a space after 。 or 、: " .. l) end
				end
			end
		end
	end
end)

------------------------------------------------------------------------
-- the pollution sensitivity and pollution control lines (D-20261117-03)
------------------------------------------------------------------------

-- the approved wording, line by line: section 4 of
-- the pollution sensitivity table, v2 (sensitivity line,
-- the first decade's explanation, then the pollution control line)
local SEC4 = (function()
return {
	europe = {
		[1900] = { ja = { "住民の公害の感度 25%： 工場の煙は暮らしの一部です。", "現代の水準を100%とした値です。" }, en = { "Residents' pollution sensitivity 25%: Factory smoke is part of daily life.", "100% is the modern level." } },
		[1920] = { ja = { "住民の公害の感度 25% → 28%： 都市で煤煙を減らす運動が広がります。" }, en = { "Residents' pollution sensitivity 25% → 28%: Smoke abatement campaigns spread in the cities." } },
		[1930] = { ja = { "住民の公害の感度 28% → 30%： 住民が煙を少しずつ気にしはじめます。" }, en = { "Residents' pollution sensitivity 28% → 30%: Residents slowly begin to mind the smoke." } },
		[1950] = { ja = { "住民の公害の感度 30% → 38%： ロンドンの霧の惨事で、煙が命にかかわると知られます。", "1950年から、新しい公害対策「電気集塵機」を、産業ウィンドウから入れられます。" }, en = { "Residents' pollution sensitivity 30% → 38%: The London smog disaster shows that smoke can kill.", "From 1950, a new pollution control, \"Electrostatic precipitators\", can be fitted from the industry window." } },
		[1960] = { ja = { "住民の公害の感度 38% → 50%： 大気浄化の法律で、煙を出さない地区が広がります。" }, en = { "Residents' pollution sensitivity 38% → 50%: Clean air laws spread smokeless zones." } },
		[1970] = { ja = { "1970年から、新しい公害対策「排煙脱硫装置」を、産業ウィンドウから入れられます。" }, en = { "From 1970, a new pollution control, \"Flue-gas desulphurisation\", can be fitted from the industry window." } },
		[1980] = { ja = { "住民の公害の感度 50% → 70%： 酸性雨で森が枯れ、工場の煙への反発が強まります。" }, en = { "Residents' pollution sensitivity 50% → 70%: Acid rain kills forests and anger at factory smoke grows." } },
		[1990] = { ja = { "1990年から、新しい公害対策「脱硝・触媒装置」を、産業ウィンドウから入れられます。" }, en = { "From 1990, a new pollution control, \"DeNOx and catalysts\", can be fitted from the industry window." } },
		[2000] = { ja = { "住民の公害の感度 70% → 85%： 欧州全体で大気の質の基準ができます。" }, en = { "Residents' pollution sensitivity 70% → 85%: Europe-wide air quality standards arrive." } },
		[2010] = { ja = { "住民の公害の感度 85% → 100%： ディーゼルゲートで、都市の空気を見る目が一段と厳しくなります。", "2010年から、新しい公害対策「高度処理」を、産業ウィンドウから入れられます。" }, en = { "Residents' pollution sensitivity 85% → 100%: After Dieselgate, residents watch city air more closely than ever.", "From 2010, a new pollution control, \"Advanced treatment\", can be fitted from the industry window." } },
	},
	north_america = {
		[1900] = { ja = { "住民の公害の感度 25%： 煙はまだ繁栄のしるしです。", "現代の水準を100%とした値です。" }, en = { "Residents' pollution sensitivity 25%: Smoke is still a sign of prosperity.", "100% is the modern level." } },
		[1920] = { ja = { "住民の公害の感度 25% → 28%： 車と工場が増え、都市の空気が話題になります。" }, en = { "Residents' pollution sensitivity 25% → 28%: More cars and factories make city air a topic." } },
		[1930] = { ja = { "住民の公害の感度 28% → 30%： 市の煤煙条例が増えます。" }, en = { "Residents' pollution sensitivity 28% → 30%: More cities pass smoke ordinances." } },
		[1940] = { ja = { "住民の公害の感度 30% → 33%： 煤煙を条例で抑えた都市が現れます。" }, en = { "Residents' pollution sensitivity 30% → 33%: Some cities show that smoke can be curbed by law." } },
		[1950] = { ja = { "住民の公害の感度 33% → 35%： スモッグの事件で、煙の害が知られます。", "1950年から、新しい公害対策「電気集塵機」を、産業ウィンドウから入れられます。" }, en = { "Residents' pollution sensitivity 33% → 35%: Smog disasters make the harm of smoke known.", "From 1950, a new pollution control, \"Electrostatic precipitators\", can be fitted from the industry window." } },
		[1960] = { ja = { "住民の公害の感度 35% → 38%： 連邦が大気汚染の対策に乗り出します。" }, en = { "Residents' pollution sensitivity 35% → 38%: The federal government takes up air pollution." } },
		[1970] = { ja = { "住民の公害の感度 38% → 50%： 環境保護庁ができ、大気浄化法が改正されます。", "1970年から、新しい公害対策「排煙脱硫装置」を、産業ウィンドウから入れられます。" }, en = { "Residents' pollution sensitivity 38% → 50%: The EPA is founded and the Clean Air Act is amended.", "From 1970, a new pollution control, \"Flue-gas desulphurisation\", can be fitted from the industry window." } },
		[1980] = { ja = { "住民の公害の感度 50% → 70%： 排出の規制が当たり前になります。" }, en = { "Residents' pollution sensitivity 50% → 70%: Emission rules become a matter of course." } },
		[1990] = { ja = { "1990年から、新しい公害対策「脱硝・触媒装置」を、産業ウィンドウから入れられます。" }, en = { "From 1990, a new pollution control, \"DeNOx and catalysts\", can be fitted from the industry window." } },
		[2000] = { ja = { "住民の公害の感度 70% → 100%： 厳しい規制が定着します。" }, en = { "Residents' pollution sensitivity 70% → 100%: Strict rules are now settled." } },
		[2010] = { ja = { "2010年から、新しい公害対策「高度処理」を、産業ウィンドウから入れられます。" }, en = { "From 2010, a new pollution control, \"Advanced treatment\", can be fitted from the industry window." } },
	},
	japan = {
		[1900] = { ja = { "住民の公害の感度 25%： 工場の煙は繁栄のしるしです。", "現代の水準を100%とした値です。" }, en = { "Residents' pollution sensitivity 25%: Factory smoke is a sign of prosperity.", "100% is the modern level." } },
		[1950] = { ja = { "1950年から、新しい公害対策「電気集塵機」を、産業ウィンドウから入れられます。" }, en = { "From 1950, a new pollution control, \"Electrostatic precipitators\", can be fitted from the industry window." } },
		[1960] = { ja = { "住民の公害の感度 25% → 30%： 工業化の陰で、公害病が問題になりはじめます。" }, en = { "Residents' pollution sensitivity 25% → 30%: Pollution diseases begin to surface behind the industrial boom." } },
		[1970] = { ja = { "住民の公害の感度 30% → 50%： 公害国会と環境庁の発足で、住民の目が一気に厳しくなります。", "1970年から、新しい公害対策「排煙脱硫装置」を、産業ウィンドウから入れられます。" }, en = { "Residents' pollution sensitivity 30% → 50%: The Pollution Diet and the new Environment Agency make residents far stricter at once.", "From 1970, a new pollution control, \"Flue-gas desulphurisation\", can be fitted from the industry window." } },
		[1980] = { ja = { "住民の公害の感度 50% → 70%： 排ガス規制と被害の補償の制度が定着します。" }, en = { "Residents' pollution sensitivity 50% → 70%: Exhaust rules and compensation for victims become settled." } },
		[1990] = { ja = { "1990年から、新しい公害対策「脱硝・触媒装置」を、産業ウィンドウから入れられます。" }, en = { "From 1990, a new pollution control, \"DeNOx and catalysts\", can be fitted from the industry window." } },
		[2000] = { ja = { "住民の公害の感度 70% → 100%： 環境基本法ができ、環境省が発足します。" }, en = { "Residents' pollution sensitivity 70% → 100%: The Basic Environment Law and the new Ministry of the Environment." } },
		[2010] = { ja = { "2010年から、新しい公害対策「高度処理」を、産業ウィンドウから入れられます。" }, en = { "From 2010, a new pollution control, \"Advanced treatment\", can be fitted from the industry window." } },
	},
}
end)()

-- the first two pollution controls (D-20261215-01): level 1 in 1910 (no
-- "new", the first), level 2 in 1930, after the decade's sensitivity line,
-- every region
for _, byDecade in pairs(SEC4) do
	for _, c in ipairs({
		{ 1910, "1910年から、公害対策「沈殿・ろ過設備」を、産業ウィンドウから入れられます。", "From 1910, the pollution control \"Settling tanks and filters\" can be fitted from the industry window." },
		{ 1930, "1930年から、新しい公害対策「サイクロン集塵機」を、産業ウィンドウから入れられます。", "From 1930, a new pollution control, \"Cyclone dust collectors\", can be fitted from the industry window." },
	}) do
		local e = byDecade[c[1]] or { ja = {}, en = {} }
		e.ja[#e.ja + 1] = c[2]
		e.en[#e.en + 1] = c[3]
		byDecade[c[1]] = e
	end
end

-- the seventh pollution control (D-20261117-51): its line in 2030, in
-- the same approved form as the others, every region
for _, byDecade in pairs(SEC4) do
	local e = byDecade[2030] or { ja = {}, en = {} }
	e.ja[#e.ja + 1] = "2030年から、新しい公害対策「ゼロエミッション設備」を、産業ウィンドウから入れられます。"
	e.en[#e.en + 1] = "From 2030, a new pollution control, \"Zero-emission plant\", can be fitted from the industry window."
	byDecade[2030] = e
end

local POLLUTION_ONLY = { speeds = false, emissions = false, sensitivity = true, controls = true }

T.test("sensitivity / control lines: exactly the approved wording of every region and decade", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local want = SEC4[r][d] or { ja = {}, en = {} }
			local got = texts.runtimeLines(r, d, POLLUTION_ONLY)
			for _, lang in ipairs({ "ja", "en" }) do
				T.eq(table.concat(got[lang], "\n"), table.concat(want[lang], "\n"), r .. " " .. d .. " " .. lang)
			end
		end
	end
end)

T.test("sensitivity lines: only in the decades whose value changes, the last one not said to be the last", function()
	local function decades(r)
		local out = {}
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local c = texts.sensitivityChange(r, d)
			if c then
				out[#out + 1] = d
				T.eq(c.cap, nil, r .. " " .. d .. ": no cap (D-20261219-06)")
				T.eq(#texts.sensitivityLines(r, d).ja, d == texts.FIRST_DECADE and 2 or 1, r .. " " .. d)
				-- every change has its reason
				T.truthy(texts.sensitivity.reasons[r][d], r .. " " .. d .. " has a reason")
			else
				T.eq(#texts.sensitivityLines(r, d).ja, 0, r .. " " .. d .. " says nothing")
			end
		end
		return table.concat(out, ",")
	end
	T.eq(decades("europe"), "1900,1920,1930,1950,1960,1980,2000,2010")
	T.eq(decades("north_america"), "1900,1920,1930,1940,1950,1960,1970,1980,2000")
	T.eq(decades("japan"), "1900,1960,1970,1980,2000")
	-- the numbers come from exposure_pollution_rating's table, the region
	-- asked for (an unknown region: Europe's)
	local X = require "hummer_age_of_mobility::/features/exposure_pollution_rating/exposure.lua"
	local saved = X.REGION_ERA_FACTOR.japan
	X.REGION_ERA_FACTOR.japan = { { from = 1990, value = 1 }, { from = 0, value = 0.5 } }
	local ok, err = pcall(function()
		-- no reason written for 1990: the value alone, no colon left over
		T.eq(texts.sensitivityLines("japan", 1990).ja[1], "住民の公害の感度 50% → 100%",
			"a corrected table corrects the line (no reason written for 1990)")
		T.eq(texts.sensitivityLines("japan", 1990, "en").en[1], "Residents' pollution sensitivity 50% → 100%")
		T.eq(#texts.sensitivityLines("japan", 1970).ja, 0)
	end)
	X.REGION_ERA_FACTOR.japan = saved
	if not ok then error(err, 0) end
	T.eq(table.concat(texts.sensitivityLines("mars", 1950).ja, "\n"), table.concat(texts.sensitivityLines("europe", 1950).ja, "\n"))
	T.eq(#texts.sensitivityLines("europe", nil).ja, 0)
end)

T.test("sensitivity lines: no decade of any region says the value rises no further (D-20261219-06)", function()
	for _, r in ipairs({ "europe", "north_america", "japan", "mars" }) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local got = texts.sensitivityLines(r, d)
			for _, lang in ipairs({ "ja", "en" }) do
				local s = table.concat(got[lang], "\n")
				T.eq(s:find("これ以上", 1, true), nil, r .. " " .. d .. " " .. lang .. ": " .. s)
				T.eq(s:find("rises no further", 1, true), nil, r .. " " .. d .. " " .. lang .. ": " .. s)
				-- a line never ends on the label's colon
				for _, line in ipairs(got[lang]) do
					T.eq(line:find("[：:]%s*$"), nil, r .. " " .. d .. " " .. lang .. ": " .. line)
				end
			end
		end
	end
	T.eq(texts.sensitivity.cap, nil)
	T.eq(texts.runtimeStrings().sens_cap, nil, "the unused text is not offered to the translations")
end)

T.test("control lines: the years and names of industry_upgrades' pollution steps, the same in every region", function()
	local upol = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
	local seen = 0
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local want = { ja = {}, en = {} }
		for i, st in ipairs(upol.STEPS) do
			if math.floor(st.year / 10) * 10 == d then
				seen = seen + 1
				want.ja[#want.ja + 1] = st.year .. "年から、" .. (i == 1 and "" or "新しい") .. "公害対策「" .. st.name.ja .. "」を、産業ウィンドウから入れられます。"
				want.en[#want.en + 1] = "From " .. st.year .. ", " .. (i == 1 and 'the pollution control "' .. st.name.en .. '"' or 'a new pollution control, "' .. st.name.en .. '",') .. " can be fitted from the industry window."
			end
		end
		for _, lang in ipairs({ "ja", "en" }) do
			T.eq(table.concat(texts.controlLines(d)[lang], "\n"), table.concat(want[lang], "\n"), d .. " " .. lang)
			for _, r in ipairs(region.REGIONS) do
				T.eq(table.concat(texts.runtimeLines(r, d, { speeds = false, emissions = false, controls = true })[lang], "\n"),
					table.concat(want[lang], "\n"), r .. " " .. d .. " " .. lang)
			end
		end
	end
	T.eq(seen, #upol.STEPS, "every step lands in a written decade")
	T.eq(texts.controlSteps(1970)[1].name.ja, "排煙脱硫装置")
	T.eq(texts.controlSteps(1970)[1].year, 1970)
	-- a moved step moves its line
	local saved = upol.STEPS[4].year
	upol.STEPS[4].year = 1975
	local ok, err = pcall(function()
		T.truthy(texts.controlLines(1970).ja[1]:find("^1975年から、"))
	end)
	upol.STEPS[4].year = saved
	if not ok then error(err, 0) end
	-- none in 1900 and 1920 any more: level 1 from 1910, level 2 from 1930
	-- (D-20261215-01)
	T.eq(#texts.controlLines(1900).ja, 0); T.eq(#texts.controlLines(1920).ja, 0)
	T.eq(#texts.controlLines(1940).ja, 0)
	T.eq(#texts.controlLines(nil).ja, 0)
end)

T.test("sensitivity / control lines: off by default, in order after the emission lines, wrap-friendly", function()
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			-- an old caller or notice knows nothing of them
			for _, show in ipairs({ {}, { express = 1 } }) do
				local all = table.concat(texts.runtimeLines(r, d, show).ja, "\n")
				T.eq(all:find("住民の公害の感度", 1, true), nil, r .. " " .. d)
				T.eq(all:find("を、産業ウィンドウから入れられます", 1, true), nil, r .. " " .. d)
			end
			local want = {}
			for _, part in ipairs({ texts.emissionLines(r, d), texts.sensitivityLines(r, d), texts.controlLines(d), texts.expectedLines(r, d) }) do
				for _, l in ipairs(part.ja) do want[#want + 1] = l end
			end
			local got = texts.runtimeLines(r, d, { sensitivity = true, controls = true })
			T.eq(table.concat(got.ja, "\n"), table.concat(want, "\n"), r .. " " .. d .. " order")
			for _, lang in ipairs({ "ja", "en" }) do
				for _, l in ipairs(got[lang]) do
					for run in l:gmatch("%S+") do
						for _, bad in ipairs({ "。", "、", "：" }) do
							T.truthy(run:sub(1, #bad) ~= bad, r .. " " .. d .. " run starts with " .. bad .. ": " .. l)
						end
					end
					if lang == "ja" then T.eq(l:find("[。、]%s"), nil, "a space after 。 or 、: " .. l) end
				end
			end
		end
	end
	-- a written decade carries them at the end of its systems lines
	local t = texts.decadeText("japan", 1970, POLLUTION_ONLY)
	local sys = table.concat(t.impacts.systems.ja, "\n")
	T.truthy(sys:find(SEC4.japan[1970].ja[1], 1, true), sys)
	T.truthy(sys:find(SEC4.japan[1970].ja[2], 1, true), sys)
end)

T.test("sensitivity / control lines: the notice, the popup and the game script follow the features' on/off", function()
	local build = T.mock.useFn(NOTICE .. "@build")
	local sens = SEC4.japan[1970].en[1]
	local ctl = SEC4.japan[1970].en[2]
	local function desc(p)
		local base = { kind = "era", region = "japan", decade = 1970, speeds = false, emissions = false }
		for k, v in pairs(p) do base[k] = v end
		return build(base, "en").description
	end
	local d = desc({ sensitivity = true, controls = true })
	T.truthy(d:find(sens, 1, true) and d:find(ctl, 1, true), d)
	T.truthy(d:find("\n\n" .. sens .. "\n" .. ctl, 1, true), "after a blank line, in order")
	d = desc({ sensitivity = false, controls = true })
	T.eq(d:find(sens, 1, true), nil); T.truthy(d:find(ctl, 1, true))
	d = desc({ sensitivity = true, controls = false })
	T.truthy(d:find(sens, 1, true)); T.eq(d:find(ctl, 1, true), nil)
	-- a notice from before the fields: neither
	d = desc({})
	T.eq(d:find(sens, 1, true), nil); T.eq(d:find(ctl, 1, true), nil)
	-- the popup: from the features' switches (controls need emission_factors too)
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local function popup(on, decade)
		local p = view.popup({
			lang = "ja", tr = function(id, key, fb) return text.get(id, key, fb, "ja") end,
			isOn = function(id)
				if on[id] ~= nil then return on[id] end
				return id == "era_and_region" or id == "aom_window"
			end,
			era = { region = "japan" }, texts = texts, region = region, decade = decade or 1970,
		})
		local all = {}
		for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
		return table.concat(all, "\n")
	end
	-- the popup also shows the boost (industry_upgrades alone), so the
	-- control is looked for by its own piece of the line. Since
	-- D-20261120-26 the boost has no level in the 1970s: its own line is
	-- looked for in 1980 (Robotisation)
	local sj = SEC4.japan[1970].ja[1]
	local cj, bj = "新しい公害対策「排煙脱硫装置」", "新しい増産「ロボット化」"
	local both = "1970年から、" .. cj .. "を、産業ウィンドウから入れられます。"
	local all = popup({ exposure_pollution_rating = true, industry_upgrades = true, emission_factors = true })
	T.truthy(all:find(sj, 1, true) and all:find(both, 1, true), all)
	T.eq(all:find("新しい増産", 1, true), nil, "no boost level in the 1970s")
	all = popup({ exposure_pollution_rating = false, industry_upgrades = true, emission_factors = false })
	T.eq(all:find(sj, 1, true), nil); T.eq(all:find(cj, 1, true), nil)
	all = popup({ exposure_pollution_rating = false, industry_upgrades = true, emission_factors = false }, 1980)
	T.truthy(all:find("\n1980年から、" .. bj .. "を、産業ウィンドウから入れられます。", 1, true), "the boost alone without emission_factors")
	all = popup({ exposure_pollution_rating = true, industry_upgrades = false, emission_factors = true })
	T.truthy(all:find(sj, 1, true)); T.eq(all:find(cj, 1, true), nil)
	T.eq(popup({ exposure_pollution_rating = true, industry_upgrades = false, emission_factors = true }, 1980):find(bj, 1, true), nil)
	all = popup({ exposure_pollution_rating = false, industry_upgrades = true, emission_factors = true })
	T.eq(all:find(sj, 1, true), nil); T.truthy(all:find(both, 1, true))
	all = popup({})
	T.eq(all:find(sj, 1, true), nil, "not in the index: none"); T.eq(all:find(cj, 1, true), nil)
	T.eq(popup({}, 1980):find(bj, 1, true), nil)
	-- the game script marks them in the notice
	local NOTIFICATION = 4
	local function sent(params, ids)
		local w = T.mock.world()
		w.year = 1970
		w.configDict = { nameList = "::/names/japan/japan.names" }
		w.modParams = params
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		T.worker(ids, w).update(nil, w.state, 1)
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then return c.p.params end
		end
		return nil
	end
	local ids = { "era_and_region", "exposure_pollution_rating", "industry_upgrades", "emission_factors" }
	local p = sent({ era_and_region__notices = NOTIFICATION }, ids)
	T.eq(p.sensitivity, true); T.eq(p.controls, true)
	p = sent({ era_and_region__notices = NOTIFICATION, exposure_pollution_rating = 1 }, ids)
	T.eq(p.sensitivity, false); T.eq(p.controls, true)
	p = sent({ era_and_region__notices = NOTIFICATION, emission_factors = 1 }, ids)
	T.eq(p.sensitivity, true); T.eq(p.controls, false, "no measure without emission_factors")
	p = sent({ era_and_region__notices = NOTIFICATION, industry_upgrades = 1 }, ids)
	T.eq(p.controls, false)
	p = sent({ era_and_region__notices = NOTIFICATION }, { "era_and_region" })
	T.eq(p.sensitivity, false); T.eq(p.controls, false)
end)

------------------------------------------------------------------------
-- the boost in the pollution control line, the clean building line
-- (D-20261119-15)
------------------------------------------------------------------------

-- The line (N18, 2026-11-26): the year first, the names without their
-- years, and a boost level with a group A name of its own (aName,
-- D-20261120-26) or a raw industries' name of its own (rawName, decided
-- 2026-11-23, 「A」) names them in a sentence after the line
local function piece(kind, i, st, lang)
	local ja = { pollution = "公害対策", boost = "増産" }
	local en = { pollution = "pollution control", boost = "boost" }
	if lang == "ja" then return (i == 1 and "" or "新しい") .. ja[kind] .. "「" .. st.name.ja .. "」" end
	if i == 1 then return "the " .. en[kind] .. ' "' .. st.name[lang] .. '"' end
	return "a new " .. en[kind] .. ', "' .. st.name[lang] .. '",'
end
local function names(st, lang)
	local a = type(st.aName) == "table" and st.aName[lang] ~= st.name[lang] and st.aName[lang] or nil
	local r = type(st.rawName) == "table" and st.rawName[lang] ~= st.name[lang] and st.rawName[lang] or nil
	if not a and not r then return "" end
	if lang == "ja" then
		local note = {}
		if a then note[#note + 1] = "炉を使う工場では「" .. a .. "」" end
		if r then note[#note + 1] = "原料産業では「" .. r .. "」" end
		return "増産の設備は、" .. table.concat(note, "、") .. "という名前です。"
	end
	local note = {}
	if a then note[#note + 1] = '"' .. a .. '" at furnace works' end
	if r then note[#note + 1] = '"' .. r .. '" at raw industries' end
	return " The boost is called " .. table.concat(note, " and ") .. "."
end
local LEAD = { ja = "{1}年から、", en = "From {1}, " }
local TAIL = { ja = "を、産業ウィンドウから入れられます。", en = " can be fitted from the industry window." }
local JOIN = { ja = "と、", en = " and " }
-- the whole line of a year: pollution control's step p (index pi) and
-- the boost's level b (index bi), either nil
local function upgradeLine(lang, p, pi, b, bi)
	local year = (p or b).year
	local s
	if p and b then s = piece("pollution", pi, p, lang) .. JOIN[lang] .. piece("boost", bi, b, lang)
	elseif p then s = piece("pollution", pi, p, lang)
	else s = piece("boost", bi, b, lang) end
	return (LEAD[lang]:gsub("{1}", tostring(year))) .. s .. TAIL[lang] .. (b and names(b, lang) or "")
end

T.test("upgrade lines: the pollution control and the boost of each year in one line, either alone when the other is off", function()
	local upol = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
	local ub = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
	T.eq(#upol.STEPS, #ub.STEPS)
	-- D-20261120-26: the boost's years 1900, 1910, 1920, 1935, 1955, 1980
	-- and 2030; pollution control's 1910, 1930, 1950, 1970, 1990, 2010 and
	-- 2030 (D-20261215-01). A year both have is one line, a year of either
	-- alone its own line, in the order of the years.
	-- Each decade's lines: { pollution control's step, the boost's level }
	-- (nil: none that year)
	local want = {
		[1900] = { { nil, 1 } }, [1910] = { { 1, 2 } }, [1920] = { { nil, 3 } }, [1930] = { { 2, nil }, { nil, 4 } },
		[1940] = {}, [1950] = { { 3, nil }, { nil, 5 } }, [1960] = {}, [1970] = { { 4, nil } },
		[1980] = { { nil, 6 } }, [1990] = { { 5, nil } }, [2000] = {}, [2010] = { { 6, nil } }, [2020] = {},
		[2030] = { { 7, 7 } },
	}
	local seen = 0
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		local lines = want[d] or {}
		for _, lang in ipairs({ "ja", "en" }) do
			local both, pol, bst = {}, {}, {}
			for _, l in ipairs(lines) do
				local p, b = l[1] and upol.STEPS[l[1]], l[2] and ub.STEPS[l[2]]
				both[#both + 1] = upgradeLine(lang, p, l[1], b, l[2])
				if p then pol[#pol + 1] = upgradeLine(lang, p, l[1]) end
				if b then bst[#bst + 1] = upgradeLine(lang, nil, nil, b, l[2]) end
			end
			T.eq(table.concat(texts.upgradeLines(d, true, true)[lang], "\n"), table.concat(both, "\n"), d .. " " .. lang)
			T.eq(table.concat(texts.upgradeLines(d, true, false)[lang], "\n"), table.concat(pol, "\n"), d .. " " .. lang .. " control only")
			T.eq(table.concat(texts.upgradeLines(d, false, true)[lang], "\n"), table.concat(bst, "\n"), d .. " " .. lang .. " boost only")
			T.eq(#texts.upgradeLines(d, false, false)[lang], 0)
			for _, r in ipairs(region.REGIONS) do
				T.eq(table.concat(texts.runtimeLines(r, d, { speeds = false, emissions = false, controls = true, boosts = true })[lang], "\n"), table.concat(both, "\n"), r .. " " .. d)
				T.eq(table.concat(texts.runtimeLines(r, d, { speeds = false, emissions = false, boosts = true })[lang], "\n"),
					table.concat(bst, "\n"), r .. " " .. d .. " boost only")
			end
		end
		for _, l in ipairs(lines) do seen = seen + (l[1] and 1 or 0) + (l[2] and 1 or 0) end
	end
	T.eq(seen, 14, "every step and level once")
	-- the wording asked for, word for word. Pollution control's level 1 in
	-- 1910 (the first: no "new"), in one line with the boost's level 2 of
	-- the same year; level 2 in 1930 its own line before the boost's 1935
	-- (D-20261215-01); 1900 and 1920 the boost's alone
	T.eq(texts.upgradeLines(1910, true, true).ja[1], "1910年から、公害対策「沈殿・ろ過設備」と、新しい増産「工場棟の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の大型化」、原料産業では「宿舎」という名前です。")
	T.eq(texts.upgradeLines(1910, true, true).en[1], 'From 1910, the pollution control "Settling tanks and filters" and a new boost, "New factory hall", can be fitted from the industry window. The boost is called "Larger furnaces" at furnace works and "Bunkhouses" at raw industries.')
	T.eq(#texts.upgradeLines(1910, true, true).ja, 1)
	T.eq(texts.upgradeLines(1910, true, false).en[1], 'From 1910, the pollution control "Settling tanks and filters" can be fitted from the industry window.')
	T.eq(texts.upgradeLines(1930, true, true).ja[1], "1930年から、新しい公害対策「サイクロン集塵機」を、産業ウィンドウから入れられます。")
	T.eq(texts.upgradeLines(1930, true, true).en[1], 'From 1930, a new pollution control, "Cyclone dust collectors", can be fitted from the industry window.')
	T.eq(texts.upgradeLines(1930, true, false).en[1], 'From 1930, a new pollution control, "Cyclone dust collectors", can be fitted from the industry window.')
	T.eq(texts.upgradeLines(1900, true, true).ja[1], "1900年から、増産「作業場の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の増設」、原料産業では「作業員小屋」という名前です。")
	T.eq(texts.upgradeLines(1900, true, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window. The boost is called "Extra furnaces" at furnace works and "Workers\' huts" at raw industries.')
	T.eq(#texts.upgradeLines(1900, true, false).ja, 0, "no pollution control in 1900")
	T.eq(#texts.upgradeLines(1920, true, false).ja, 0, "nor in 1920")
	T.eq(texts.upgradeLines(1920, true, true).ja[1], "1920年から、新しい増産「機械化」を、産業ウィンドウから入れられます。増産の設備は、原料産業では「食堂」という名前です。")
	T.eq(texts.upgradeLines(1920, true, true).en[1], 'From 1920, a new boost, "Mechanisation", can be fitted from the industry window. The boost is called "Canteen" at raw industries.')
	T.eq(texts.upgradeLines(1920, false, true).en[1], 'From 1920, a new boost, "Mechanisation", can be fitted from the industry window. The boost is called "Canteen" at raw industries.')
	T.eq(texts.upgradeLines(1900, false, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window. The boost is called "Extra furnaces" at furnace works and "Workers\' huts" at raw industries.')
	-- the boost's own lines of the new years, group A's name where it
	-- differs (aom-text's form 「3.A」, D-20261120-26), the raw industries'
	-- after it (decided 2026-11-23, 「A」); the third level's
	-- A name is every group's, its raw name its own
	T.eq(texts.upgradeLines(1910, false, true).ja[1], "1910年から、新しい増産「工場棟の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の大型化」、原料産業では「宿舎」という名前です。")
	T.eq(texts.upgradeLines(1910, false, true).en[1], 'From 1910, a new boost, "New factory hall", can be fitted from the industry window. The boost is called "Larger furnaces" at furnace works and "Bunkhouses" at raw industries.')
	T.eq(texts.upgradeLines(1930, true, true).ja[2], "1935年から、新しい増産「流れ作業の機械化」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「連続式設備への転換」、原料産業では「社宅」という名前です。")
	T.eq(texts.upgradeLines(1920, false, true).ja[1], "1920年から、新しい増産「機械化」を、産業ウィンドウから入れられます。増産の設備は、原料産業では「食堂」という名前です。")
	-- the A and raw names' run-time keys, as the other names' (the keys
	-- industry_upgrades.lua's F.runtimeStrings writes)
	T.eq(texts.stepNameKeyA(2), "hummer_age_of_mobility_industry_upgrades__r__step_boost_a_2")
	T.eq(texts.stepNameKeyRaw(2), "hummer_age_of_mobility_industry_upgrades__r__step_boost_raw_2")
	local iu = require "hummer_age_of_mobility::/features/industry_upgrades.lua"
	for i, st in ipairs(ub.STEPS) do
		T.eq(iu.runtimeStrings["step_boost_raw_" .. i].en, st.rawName.en, "raw name key " .. i)
	end
	T.eq(texts.upgradeLines(1950, true, true).ja[2], "1955年から、新しい増産「自動化」を、産業ウィンドウから入れられます。増産の設備は、原料産業では「診療所」という名前です。")
	T.eq(texts.upgradeLines(1950, true, true).en[2], 'From 1955, a new boost, "Automation", can be fitted from the industry window. The boost is called "Works clinic" at raw industries.')
	-- a raw or A name the same as the level's is left out: raw only, A
	-- only, neither (the names changed for the test and put back)
	local s1, s2, s3 = { a = ub.STEPS[1].aName, r = ub.STEPS[1].rawName }, { r = ub.STEPS[2].rawName }, { r = ub.STEPS[3].rawName }
	local okSame, errSame = pcall(function()
		ub.STEPS[1].rawName = { ja = "作業場の増築", en = "Workshop extension" }
		T.eq(texts.upgradeLines(1900, false, true).ja[1], "1900年から、増産「作業場の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の増設」という名前です。")
		T.eq(texts.upgradeLines(1900, false, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window. The boost is called "Extra furnaces" at furnace works.')
		ub.STEPS[1].aName = { ja = "作業場の増築", en = "Workshop extension" }
		ub.STEPS[1].rawName = s1.r
		T.eq(texts.upgradeLines(1900, false, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window. The boost is called "Workers\' huts" at raw industries.')
		ub.STEPS[1].aName = nil
		T.eq(texts.upgradeLines(1900, false, true).ja[1], "1900年から、増産「作業場の増築」を、産業ウィンドウから入れられます。増産の設備は、原料産業では「作業員小屋」という名前です。")
		T.eq(texts.upgradeLines(1900, true, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window. The boost is called "Workers\' huts" at raw industries.', "no pollution control in 1900 (D-20261215-01)")
		-- in the line both share (1910, D-20261215-01): the raw name left out
		ub.STEPS[2].rawName = nil
		T.eq(texts.upgradeLines(1910, true, true).en[1], 'From 1910, the pollution control "Settling tanks and filters" and a new boost, "New factory hall", can be fitted from the industry window. The boost is called "Larger furnaces" at furnace works.')
		ub.STEPS[2].rawName = s2.r
		ub.STEPS[1].rawName = { ja = "作業場の増築", en = "Workshop extension" }
		T.eq(texts.upgradeLines(1900, false, true).ja[1], "1900年から、増産「作業場の増築」を、産業ウィンドウから入れられます。")
		T.eq(texts.upgradeLines(1900, false, true).en[1], 'From 1900, the boost "Workshop extension" can be fitted from the industry window.')
		ub.STEPS[3].rawName = nil
		T.eq(texts.upgradeLines(1920, true, true).en[1], 'From 1920, a new boost, "Mechanisation", can be fitted from the industry window.')
	end)
	ub.STEPS[1].aName, ub.STEPS[1].rawName, ub.STEPS[2].rawName, ub.STEPS[3].rawName = s1.a, s1.r, s2.r, s3.r
	if not okSame then error(errSame, 0) end
	-- the pollution control alone is the line as before
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		T.eq(table.concat(texts.upgradeLines(d, true, false).ja, "\n"), table.concat(texts.controlLines(d).ja, "\n"))
	end
	-- no step: nothing
	T.eq(#texts.upgradeLines(1940, true, true).ja, 0)
	T.eq(#texts.upgradeLines(nil, true, true).ja, 0)
	T.eq(#texts.boostSteps(nil), 0)
	-- a year with only one of them: that one alone; a moved boost level
	-- moves its own part only
	-- (the boost's level 2, sharing 1910 with pollution control's level 1,
	-- D-20261215-01)
	local saved = ub.STEPS[2].year
	ub.STEPS[2].year = 1915
	local ok, err = pcall(function()
		local l = texts.upgradeLines(1910, true, true)
		T.eq(#l.ja, 2)
		T.eq(l.ja[1], "1910年から、公害対策「沈殿・ろ過設備」を、産業ウィンドウから入れられます。")
		T.eq(l.ja[2], "1915年から、新しい増産「工場棟の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の大型化」、原料産業では「宿舎」という名前です。")
		T.eq(l.en[2], "From 1915, a new boost, \"New factory hall\", can be fitted from the industry window. The boost is called \"Larger furnaces\" at furnace works and \"Bunkhouses\" at raw industries.")
		ub.STEPS[2].year = 1905
		l = texts.upgradeLines(1910, true, true)
		T.eq(#l.ja, 1); T.eq(l.ja[1], "1910年から、公害対策「沈殿・ろ過設備」を、産業ウィンドウから入れられます。")
		l = texts.upgradeLines(1900, true, true)
		T.eq(#l.ja, 2, "1900 and 1905: a line each")
		T.eq(l.ja[2], "1905年から、新しい増産「工場棟の増築」を、産業ウィンドウから入れられます。増産の設備は、炉を使う工場では「炉の大型化」、原料産業では「宿舎」という名前です。")
	end)
	ub.STEPS[2].year = saved
	if not ok then error(err, 0) end
	-- wrap-friendly as the other lines
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		for _, l in ipairs(texts.upgradeLines(d, true, true).ja) do T.eq(l:find("[。、]%s"), nil, l) end
	end
end)

local CLEAN = {
	both = { ja = "低公害型のメンテナンス設備と車庫を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean maintenance buildings and depots can now be built: less pollution and noise, more upkeep." },
	maintenance = { ja = "低公害型のメンテナンス設備を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean maintenance buildings can now be built: less pollution and noise, more upkeep." },
	depot = { ja = "低公害型の車庫を建てられるようになります。公害と騒音が少なく、維持費は高めです。",
		en = "Clean depots can now be built: less pollution and noise, more upkeep." },
}

T.test("clean building line: 1970 in every region, the names of the features that are on, from their YEAR_FROM", function()
	local cm = require "hummer_age_of_mobility::/features/clean_maintenance/logic.lua"
	local cd = require "hummer_age_of_mobility::/features/clean_depot/logic.lua"
	T.eq(cm.YEAR_FROM, 1970); T.eq(cd.YEAR_FROM, 1970)
	for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
		for _, lang in ipairs({ "ja", "en" }) do
			local function line(m, dp) return table.concat(texts.cleanLines(d, m, dp)[lang], "\n") end
			if d == 1970 then
				T.eq(line(true, true), CLEAN.both[lang], lang)
				T.eq(line(true, false), CLEAN.maintenance[lang], lang)
				T.eq(line(false, true), CLEAN.depot[lang], lang)
			else
				T.eq(line(true, true), "", d .. " " .. lang)
			end
			T.eq(line(false, false), "", d .. " " .. lang)
			T.eq(line(nil, nil), "", d .. " " .. lang)
		end
	end
	T.eq(#texts.cleanLines(nil, true, true).ja, 0)
	T.eq(#texts.cleanLines("x", true, true).ja, 0)
	-- in every region, after the upgrade lines and before the expected
	-- speeds; off by default (an old caller or notice)
	for _, r in ipairs(region.REGIONS) do
		for _, lang in ipairs({ "ja", "en" }) do
			local want = {}
			local function add(l) for _, x in ipairs(l[lang]) do want[#want + 1] = x end end
			add(texts.emissionLines(r, 1970)); add(texts.upgradeLines(1970, true, true)); add({ ja = { CLEAN.both.ja }, en = { CLEAN.both.en } })
			add(texts.expectedLines(r, 1970))
			T.eq(table.concat(texts.runtimeLines(r, 1970, { controls = true, boosts = true, cleanMaintenance = true, cleanDepot = true })[lang], "\n"),
				table.concat(want, "\n"), r .. " " .. lang)
			for _, show in ipairs({ {}, { controls = true, boosts = true }, { express = 1 } }) do
				local all = table.concat(texts.runtimeLines(r, 1970, show)[lang], "\n")
				T.eq(all:find(lang == "ja" and "低公害型" or "Clean ", 1, true), nil, r .. " " .. lang)
			end
		end
		-- a written decade carries it at the end of its systems lines
		local t = texts.decadeText(r, 1970, { speeds = false, emissions = false, cleanMaintenance = true })
		T.truthy(table.concat(t.impacts.systems.ja, "\n"):find(CLEAN.maintenance.ja, 1, true), r)
	end
	-- a moved year moves the line; years that part give one line each
	local saved = cd.YEAR_FROM
	cd.YEAR_FROM = 1980
	local ok, err = pcall(function()
		T.eq(texts.cleanLines(1970, true, true).ja[1], CLEAN.maintenance.ja)
		T.eq(texts.cleanLines(1980, true, true).ja[1], CLEAN.depot.ja)
		T.eq(#texts.cleanLines(1980, true, false).ja, 0)
	end)
	cd.YEAR_FROM = saved
	if not ok then error(err, 0) end
end)

T.test("boost / clean building lines: the notice, the popup and the game script follow the features' on/off", function()
	local build = T.mock.useFn(NOTICE .. "@build")
	-- (D-20261120-26: the boost's level of the 1970s moved to 1980)
	local bEn = 'From 1980, a new boost, "Robotisation", can be fitted from the industry window. The boost is called "Staff welfare centre" at raw industries.'
	local function desc(p, lang)
		local base = { kind = "era", region = "europe", decade = 1970, speeds = false, emissions = false }
		for k, v in pairs(p) do base[k] = v end
		return build(base, lang or "en").description
	end
	local d = desc({ controls = true, boosts = true, cleanMaintenance = true, cleanDepot = true })
	T.eq(d:find("new boost", 1, true), nil, "no boost level in the 1970s")
	T.truthy(desc({ boosts = true, decade = 1980 }):find(bEn, 1, true), "the boost's own line in 1980")
	T.eq(desc({ boosts = false, decade = 1980 }):find(bEn, 1, true), nil)
	T.truthy(d:find(" can be fitted from the industry window.\n" .. CLEAN.both.en, 1, true), "the clean line after the upgrade line")
	d = desc({ controls = true, boosts = true, cleanMaintenance = true, cleanDepot = true }, "ja")
	T.truthy(d:find(CLEAN.both.ja, 1, true), d)
	d = desc({ cleanDepot = true })
	T.truthy(d:find(CLEAN.depot.en, 1, true)); T.eq(d:find(bEn, 1, true), nil)
	-- a notice from before the fields: none
	d = desc({ controls = true })
	T.eq(d:find(bEn, 1, true), nil); T.eq(d:find("Clean ", 1, true), nil)
	-- the popup, from the features' switches
	local view = require "hummer_age_of_mobility::/features/aom_window/view.lua"
	local text = require "hummer_age_of_mobility::/core/text.lua"
	local function popup(on, lang)
		lang = lang or "ja"
		local p = view.popup({
			lang = lang, tr = function(id, key, fb) return text.get(id, key, fb, lang) end,
			isOn = function(id)
				if on[id] ~= nil then return on[id] end
				return id == "era_and_region" or id == "aom_window"
			end,
			era = { region = "north_america" }, texts = texts, region = region, decade = 1970,
		})
		local all = {}
		for _, sec in ipairs(p.sections) do for _, l in ipairs(sec.lines) do all[#all + 1] = l end end
		return table.concat(all, "\n")
	end
	local all = popup({ clean_maintenance = true, clean_depot = true })
	T.truthy(all:find(CLEAN.both.ja, 1, true), all)
	T.truthy(popup({ clean_maintenance = true, clean_depot = true }, "en"):find(CLEAN.both.en, 1, true))
	T.truthy(popup({ clean_maintenance = true }):find(CLEAN.maintenance.ja, 1, true))
	T.truthy(popup({ clean_depot = true }):find(CLEAN.depot.ja, 1, true))
	all = popup({})
	T.eq(all:find("低公害型", 1, true), nil, "both off: none")
	T.eq(all:find("新しい増産", 1, true), nil)
	-- the game script marks them in the notice
	local NOTIFICATION = 4
	local function sent(params, ids)
		local w = T.mock.world()
		w.year = 1970
		w.configDict = { nameList = "::/names/japan/japan.names" }
		w.modParams = params
		w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
		logic.resetCache()
		T.worker(ids, w).update(nil, w.state, 1)
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then return c.p.params end
		end
		return nil
	end
	local ids = { "era_and_region", "industry_upgrades", "clean_maintenance", "clean_depot" }
	local p = sent({ era_and_region__notices = NOTIFICATION }, ids)
	T.eq(p.boosts, true); T.eq(p.cleanMaintenance, true); T.eq(p.cleanDepot, true)
	T.eq(p.controls, false, "no emission_factors: the boost alone")
	p = sent({ era_and_region__notices = NOTIFICATION }, { "era_and_region", "industry_upgrades", "emission_factors" })
	T.eq(p.controls, true); T.eq(p.boosts, true, "with emission_factors: both")
	p = sent({ era_and_region__notices = NOTIFICATION, clean_depot = 1, industry_upgrades = 1 }, ids)
	T.eq(p.boosts, false); T.eq(p.cleanMaintenance, true); T.eq(p.cleanDepot, false)
	p = sent({ era_and_region__notices = NOTIFICATION }, { "era_and_region" })
	T.eq(p.boosts, false); T.eq(p.cleanMaintenance, false); T.eq(p.cleanDepot, false)
end)

T.test("dust line: はじめます as the other lines (D-20261119-15)", function()
	local found = false
	for _, list in pairs(texts.emission) do
		for _, t in ipairs(list) do
			if type(t) == "table" and type(t.ja) == "string" then
				T.eq(t.ja:find("始めます", 1, true), nil, t.ja)
				if t.ja:find("粉じんにも目が向けられはじめます。", 1, true) then found = true end
			end
		end
	end
	T.truthy(found, "the dust line")
end)

-- D-20261116-25: town density is stage 2 and not built yet, so the region
-- intros must not promise it; D-20261116-68: the mod spans 1900 to the 2030s
T.test("region intros leave out unbuilt density; metadata says 1900 to the 2030s", function()
	for r, t in pairs(texts.regionIntro) do
		for _, w in ipairs({ "密度", "密で" }) do T.eq(t.ja:find(w, 1, true), nil, r .. " ja " .. w) end
		T.eq(t.en:lower():find("dens", 1, true), nil, r .. " en")
	end
	local fh = assert(io.open("tools/generate.lua"))
	local src = fh:read("*a")
	fh:close()
	T.eq(src:find("2050", 1, true), nil, "no 2050 in the generator")
	T.truthy(src:find("1900〜2030年代", 1, true) and src:find("1900 to the 2030s", 1, true))
end)

------------------------------------------------------------------------
-- the inflation line (D-20261117-05)
------------------------------------------------------------------------

T.test("inflation line: the first introduction's decade, the line per level, last of the run-time lines", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	T.eq(texts.inflationDecade(1900), 1900)
	T.eq(texts.inflationDecade(1905), 1910)
	T.eq(texts.inflationDecade(1950.5), 1950)
	T.eq(texts.inflationDecade(1951), 1960)
	T.eq(texts.inflationDecade(2020), 2020)
	T.eq(texts.inflationDecade(1850), 1900)
	T.eq(texts.inflationDecade(nil), nil)
	T.eq(texts.inflationDecade("x"), nil)
	T.eq(texts.inflationDecade(0 / 0), nil)
	-- the rates only, no level name (D-20261225), no explanation and no
	-- brackets (D-20261126), the
	-- numbers from price_index; "none" says nothing rises; unreadable (0)
	-- is taken as normal
	for level = 0, 5 do
		local l = texts.inflationLines(level)
		T.eq(#l.ja, 1); T.eq(#l.en, 1)
		local r = P.rates(level)
		if r.price == 0 then
			T.eq(l.ja[1], "物価と賃金は上がりません。", "ja " .. level)
			T.eq(l.en[1], "Prices and wages do not rise.", "en " .. level)
		else
			T.eq(l.ja[1], "物価は年 " .. P.percent(r.price) .. "、賃金は年 " .. P.percent(r.wage) .. " 上がります。", "ja " .. level)
			T.eq(l.en[1], "Prices rise " .. P.percent(r.price) .. " a year, wages " .. P.percent(r.wage) .. ".", "en " .. level)
		end
		T.eq(l.ja[1]:find(P.EXPLAIN.ja, 1, true), nil, "no explanation")
		for _, b in ipairs({ "（", "(", "「" }) do T.eq((l.ja[1] .. l.en[1]):find(b, 1, true), nil, "no brackets: " .. b) end
		T.eq(l.ja[1]:find("[。、]%s"), nil, "wrap-friendly")
	end
	T.eq(texts.inflationLines(3).ja[1], "物価は年 1.5%、賃金は年 2.5% 上がります。")
	T.eq(texts.inflationLines(1).en[1], "Prices and wages do not rise.")
	T.eq(texts.inflationLines(nil).ja[1], texts.inflationLines(3).ja[1], "unreadable: normal")
	local base = texts.runtimeLines("europe", 1900, {})
	local with = texts.runtimeLines("europe", 1900, { inflation = 3 })
	T.eq(#with.ja, #base.ja + 1)
	T.eq(with.ja[#with.ja], texts.inflationLines(3).ja[1])
	T.eq(with.en[#with.en], texts.inflationLines(3).en[1])
	T.eq(#texts.runtimeLines("europe", 1900, { inflation = false }).ja, #base.ja)
	T.eq(#texts.runtimeLines("europe", 1900, { inflation = "3" }).ja, #base.ja)
	-- the written entry stays as it is
	local t = texts.decadeText("europe", 1900, { inflation = 5 })
	T.truthy(table.concat(t.impacts.systems.ja, "\n"):find("物価は年 2.1%、賃金は年 3.5% 上がります。", 1, true))
	T.eq(table.concat(texts.decades.europe[1900].impacts.systems.ja, "\n"):find("賃金は年", 1, true), nil)
end)

-- the player could not tell what "Inflation: High." was to say (2026-12-25)
T.test("inflation line: in no language and at no level the setting's or the level's name, nor a placeholder left", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	T.eq(#l10n.LANGS, 13)
	local en = texts.inflationLines(3, "en").en[1]
	for _, lang in ipairs(l10n.LANGS) do
		for level = 0, 5 do
			local s = texts.inflationLines(level, lang)[lang][1]
			local what = lang .. " " .. level .. ": " .. s
			local r = P.rates(level)
			if r.price == 0 then
				T.eq(s:find("%d"), nil, what)
			else
				-- the prices' rate first: a translation with {1} and {2}
				-- changed round would give each the other's
				local price, wage = s:find(P.percent(r.price, lang), 1, true), s:find(P.percent(r.wage, lang), 1, true)
				T.truthy(price and wage and P.percent(r.price, lang) ~= P.percent(r.wage, lang), what)
				T.truthy(price < wage, what .. ": prices first")
			end
			T.eq(s:find("[{}]"), nil, what)
			-- the name came first, before a colon: no colon, and the line
			-- does not start with one of the names
			-- (Italian has one of its own: "Crescita annua: ...")
			if lang ~= "it" then T.eq(s:find(":", 1, true), nil, what) end
			T.eq(s:find("：", 1, true), nil, what)
			for i in ipairs(P.LEVELS) do
				local name = P.levelName(i, lang)
				T.truthy(name ~= "", what)
				T.eq(s:find(name, 1, true), nil, what .. " has the level's name " .. name)
			end
			if lang ~= "en" and level == 3 then T.truthy(s ~= en, what .. ": translated") end
		end
	end
end)

T.test("inflation line: the game script sends the level with the first introduction only, while price_index is on", function()
	local P = require "hummer_age_of_mobility::/core/price_index.lua"
	local NOTIFICATION = 4
	local function run(startYear, years, params, level)
		local w = T.mock.world()
		w.year = startYear
		w.configDict = { nameList = "::/names/europe/europe.names" }
		w.modParams = params
		api.engine.config.getModParams = function()
			return { [""] = { [P.SETTING_KEY] = level }, hummer_age_of_mobility = w.modParams }
		end
		P._resetForTests()
		logic.resetCache()
		local out = {}
		for _, y in ipairs(years) do
			w.year = y
			w.gameTime = w.gameTime + logic.CHECK_EVERY_MS
			logic.resetCache()
			T.worker({ "era_and_region", "price_index" }, w).update(nil, w.state, 1)
		end
		for _, c in ipairs(w.sent) do
			if c.name == "add" and c.id == "Notifications" and c.p.params.kind == "era" then out[#out + 1] = c.p.params end
		end
		P._resetForTests()
		return out
	end
	local e = run(1900, { 1900, 1910 }, { era_and_region__notices = NOTIFICATION }, 4)
	T.eq(#e, 2)
	T.eq(e[1].decade, 1900); T.eq(e[1].inflation, 4)
	T.eq(e[2].decade, 1910); T.eq(e[2].inflation, nil)
	-- a 1905 start: the 1910s are the first introduction
	e = run(1905, { 1905, 1910, 1920 }, { era_and_region__notices = NOTIFICATION }, 2)
	T.eq(#e, 2); T.eq(e[1].decade, 1910); T.eq(e[1].inflation, 2); T.eq(e[2].inflation, nil)
	-- unreadable setting: 0 (told as normal)
	e = run(1900, { 1900 }, { era_and_region__notices = NOTIFICATION }, nil)
	T.eq(e[1].inflation, 0)
	-- price_index off: none
	e = run(1900, { 1900 }, { era_and_region__notices = NOTIFICATION, price_index = 1 }, 4)
	T.eq(e[1].inflation, nil)
	-- the notice shows it; an older notice without the field does not
	local build = T.mock.useFn(NOTICE .. "@build")
	local desc = build({ kind = "era", region = "europe", decade = 1900, inflation = 5 }, "ja").description
	T.truthy(desc:find("物価は年 2.1%、賃金は年 3.5% 上がります。", 1, true), desc)
	T.eq(build({ kind = "era", region = "europe", decade = 1900 }, "ja").description:find("賃金は年", 1, true), nil)
	T.truthy(build({ kind = "era", region = "europe", decade = 1900, inflation = 0 }, "en").description:find("Prices rise 1.5% a year", 1, true))
end)

T.test("era texts: every decade's picture is a 720x405 24-bit TGA, stored bottom-up, beside the feature", function()
	local seen = {}
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t = texts.decades[r][d]
			local at = r .. " " .. d
			T.eq(t.image, "hummer_age_of_mobility::/features/era_and_region/art/" .. r .. "_" .. d .. ".tga", at)
			T.eq(seen[t.image], nil, at .. ": a picture of its own"); seen[t.image] = true
			local fh = io.open(T.root .. "/content" .. t.image:match("^hummer_age_of_mobility::(/.+)$"), "rb")
			T.truthy(fh, at .. ": the file is there")
			local h = fh and fh:read(18)
			if fh then fh:close() end
			T.truthy(h and #h == 18, at .. ": a TGA header")
			if h and #h == 18 then
				T.eq(h:byte(3), 2, at .. ": true colour, uncompressed")
				T.eq(h:byte(13) + 256 * h:byte(14), 720, at); T.eq(h:byte(15) + 256 * h:byte(16), 405, at)
				T.eq(h:byte(17), 24, at .. ": 24-bit")
				-- rows bottom-up, as vanilla's GUI pictures and the welcome banner
				T.eq(math.floor(h:byte(18) / 32) % 2, 0, at .. ": bottom-left origin")
			end
		end
	end
end)

T.test("era texts: the button's source and the picture's credit reach F.strings and strings.json", function()
	local fs = io.open(T.root .. "/strings.json", "rb")
	local js = fs:read("*a"); fs:close()
	local tips, credits = 0, 0
	for _, r in ipairs(region.REGIONS) do
		for d = texts.FIRST_DECADE, texts.LAST_DECADE, 10 do
			local t = texts.decades[r][d]
			local key = texts.eraKey(r, d)
			if t.buttonTooltip then
				tips = tips + 1
				T.eq(f.strings[key .. "_button_tip"] and f.strings[key .. "_button_tip"].en, t.buttonTooltip.en, key)
				T.truthy(js:find('"hummer_age_of_mobility_era_and_region__s__' .. key .. '_button_tip"', 1, true), key .. " in strings.json")
			end
			T.eq(f.strings[key .. "_image_credit"] and f.strings[key .. "_image_credit"].ja, t.imageCredit.ja, key)
			T.truthy(js:find('"hummer_age_of_mobility_era_and_region__s__' .. key .. '_image_credit"', 1, true), key .. " credit in strings.json")
			credits = credits + 1
			-- a CC BY / BY-SA photo says it was changed (cut and resized)
			if t.imageCredit.en:find("CC BY", 1, true) then
				T.truthy(t.imageCredit.en:find("(cropped to 16:9 and resized)", 1, true) and t.imageCredit.ja:find("切り抜き・縮小", 1, true), key .. ": changed, said so")
			end
		end
	end
	T.truthy(tips >= 30, "most buttons quote someone: " .. tips)
	T.eq(credits, 42)
end)
