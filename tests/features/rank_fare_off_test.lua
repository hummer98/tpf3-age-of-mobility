-- rank_fare_off: postRunFn sets company_growth_config's
-- ticketPriceMultiplierAtMaxLevel to 1 and leaves every other res alone.
local T = ...

local f = T.feature("rank_fare_off")

local CONFIG = "::/game_mechanics/company/company_growth_config.res"

-- api.res.genericRep (tests/mock_api.lua) with the given resources
-- ({ [name] = data }). noFind: find misses every name, only the scan finds.
-- Ids start at 11, so a scan that took a list position for an id would miss.
-- Returns the rep and the set data per name.
local function installRep(w, resources, noFind)
	local names = {}
	for name in pairs(resources) do names[#names + 1] = name end
	table.sort(names)
	local entries = {}
	for i, name in ipairs(names) do entries[i] = { name, resources[name] } end
	local rep = w.genericRep(entries, { noFind = noFind, idBase = 10 })
	return rep, rep.written
end

local function run(raw)
	return T.dispatch.runPostRun({ f }, T.options({ f }, raw or {}))
end

T.test("options: on by default", function()
	T.eq(T.options({ f }, {}).rank_fare_off.enabled, true)
end)

T.test("postRunFn: 0.5 becomes 1, other fields kept", function()
	local w = T.mock.world()
	local _, written = installRep(w, { [CONFIG] = { ticketPriceMultiplierAtMaxLevel = 0.5, enforcedLevel = 3 } })
	local ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(written[CONFIG].ticketPriceMultiplierAtMaxLevel, 1)
	T.eq(written[CONFIG].enforcedLevel, 3)
	T.eq(w.logsWith("rank_fare_off: ticketPriceMultiplierAtMaxLevel 0.5 -> 1"), 1)
end)

T.test("postRunFn: other res are not touched", function()
	local w = T.mock.world()
	local other = { ticketPriceMultiplierAtMaxLevel = 0.5 }
	local _, written = installRep(w, {
		[CONFIG] = { ticketPriceMultiplierAtMaxLevel = 2 },
		["::/game_mechanics/towns/town_ratings_sensitivity.res"] = other,
		["::/game_mechanics/company/company_notification_rank_up.res"] = { x = 1 },
	})
	run()
	T.eq(written["::/game_mechanics/towns/town_ratings_sensitivity.res"], nil)
	T.eq(written["::/game_mechanics/company/company_notification_rank_up.res"], nil)
	T.eq(other.ticketPriceMultiplierAtMaxLevel, 0.5)
	T.eq(written[CONFIG].ticketPriceMultiplierAtMaxLevel, 1)
end)

T.test("postRunFn: name spellings found by partial match", function()
	for _, name in ipairs({
		"game_mechanics/company/company_growth_config.res",
		"/game_mechanics/company/company_growth_config.res.lua",
		"::/game_mechanics/company/company_growth_config.res.lua",
	}) do
		local w = T.mock.world()
		-- find misses the base name: only the scan over the list can find it
		local _, written = installRep(w, {
			[name] = { ticketPriceMultiplierAtMaxLevel = 0.5 },
			["::/game_mechanics/company/company_growth_config_other.txt"] = { ticketPriceMultiplierAtMaxLevel = 0.5 },
		}, true)
		run()
		T.eq(written[name] and written[name].ticketPriceMultiplierAtMaxLevel, 1, name)
		T.eq(written["::/game_mechanics/company/company_growth_config_other.txt"], nil, name)
	end
end)

T.test("postRunFn: empty data gets the field", function()
	local w = T.mock.world()
	local _, written = installRep(w, { [CONFIG] = {} })
	run()
	T.eq(written[CONFIG].ticketPriceMultiplierAtMaxLevel, 1)
	T.eq(w.logsWith("nil -> 1"), 1)
end)

T.test("postRunFn: nil data, missing res, missing rep: nothing written, no error", function()
	local w = T.mock.world()
	local written = w.genericRep({ { CONFIG, nil } }).written
	local ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(written[CONFIG], nil)
	T.eq(w.logsWith("data is nil"), 1)

	w = T.mock.world()
	installRep(w, { ["::/other.res"] = { ticketPriceMultiplierAtMaxLevel = 0.5 } })
	ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(w.logsWith("not found"), 1)

	w = T.mock.world()
	api.res = {}
	ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(w.logsWith("genericRep missing"), 1)
end)

T.test("postRunFn: find raises, getAllOfType raises or returns nil: no error", function()
	local w = T.mock.world()
	local rep, written = installRep(w, { [CONFIG] = { ticketPriceMultiplierAtMaxLevel = 0.5 } })
	-- find raising: the scan still finds the config
	rep.find = function() error("no such res") end
	local ran, failed = run()
	T.eq(ran, 1); T.eq(#failed, 0)
	T.eq(written[CONFIG].ticketPriceMultiplierAtMaxLevel, 1)

	for _, all in ipairs({ function() error("bad type") end, function() return nil end }) do
		w = T.mock.world()
		rep, written = installRep(w, { [CONFIG] = { ticketPriceMultiplierAtMaxLevel = 0.5 } }, true)
		rep.getAllOfType = all
		ran, failed = run()
		T.eq(ran, 1); T.eq(#failed, 0)
		T.eq(written[CONFIG], nil)
		T.eq(w.logsWith("not found"), 1)
	end
end)

T.test("postRunFn: switched off changes nothing", function()
	local w = T.mock.world()
	local data = { ticketPriceMultiplierAtMaxLevel = 0.5 }
	local _, written = installRep(w, { [CONFIG] = data })
	local ran = run({ rank_fare_off = 1 })
	T.eq(ran, 0)
	T.eq(written[CONFIG], nil)
	T.eq(data.ticketPriceMultiplierAtMaxLevel, 0.5)
end)

T.test("no modifiers or game script: nothing runs at runFn or in the save", function()
	T.eq(f.modifiers, nil)
	T.eq(f.gameScript, nil)
	T.eq(f.gui, nil)
end)

-- D-20261117-05: the setting this feature frees is AoM's index speed now;
-- the texts say so (and that switching off makes it act twice)
T.test("texts: vanilla's inflation setting changes meaning, said in ja and en", function()
	local ja, en = f.description.ja, f.description.en
	for _, w in ipairs({ "「インフレ」の設定が", "運賃の減額と物価の両方に効きます", "を使うときは、オンにしてください" }) do T.truthy(ja:find(w, 1, true), "ja: " .. w) end
	for _, w in ipairs({ "\"Inflation\" sets both", "the fare cut and the rise in prices", "Switch this on when you use" }) do T.truthy(en:find(w, 1, true), "en: " .. w) end
	T.eq(ja:find("無視", 1, true), nil, "no longer ignored")
	T.eq(en:find("ignored", 1, true), nil, "no longer ignored")
end)
