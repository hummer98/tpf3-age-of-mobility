-- core/notice_sound: the sound the era_and_region, industry_unlock,
-- strawberries and restart notices name as soundOnMount (industry_closure's
-- failed and poor: tests/features/industry_closure_test.lua). Up to build 40456 vanilla's
-- popup played NotificationSFX.Initialize for a notice without one; 40459
-- plays soundOnMount only (at VolumeType.Notification), so these notices
-- name Initialize themselves to ring as before.
local T = ...

local SFX = "::/game_mechanics/notifications/gui/sound/notification_sfx.gres"
local INIT = { "game_mechanics/notifications/gui/sound/initialize.wav" }

-- api.gui for the call of fn: genericRep answering res (nil: find -1)
local function withGui(gui, fn)
	local hadApi = rawget(_G, "api")
	local api = hadApi or {}
	local old = api.gui
	api.gui = gui
	_G.api = api
	local ok, err = pcall(fn)
	api.gui = old
	_G.api = hadApi
	if not ok then error(err, 0) end
end

local function rep(data, asked)
	return {
		find = function(path)
			if asked then asked[#asked + 1] = path end
			return data and 7 or -1
		end,
		get = function(id)
			if id ~= 7 then error("bad id " .. tostring(id)) end
			return { data = data }
		end,
	}
end

-- vanilla 40459's rule for the sound as a notice shows up
-- (notification_popups.tl 101-103): soundOnMount at VolumeType.Notification,
-- nothing without it
local function vanillaMount(dataState, sound)
	if dataState and dataState.soundOnMount then
		sound.playRandomSoundEffect(dataState.soundOnMount, sound.VolumeType.Notification)
	end
end

T.test("notice_sound: Initialize of vanilla's notification sounds; nil when not readable", function()
	local ns = require "hummer_age_of_mobility::/core/notice_sound.lua"
	T.eq(ns.SFX, SFX)
	local asked = {}
	withGui({ genericRep = rep({ Initialize = INIT, Resolve = { "r.wav" } }, asked) }, function()
		T.eq(ns.initialize(), INIT)
		T.eq(asked[1], SFX)
	end)
	-- the resource missing (find -1), the entry missing or empty, no api.gui
	withGui({ genericRep = rep(nil) }, function() T.eq(ns.initialize(), nil) end)
	withGui({ genericRep = rep({ Resolve = { "r.wav" } }) }, function() T.eq(ns.initialize(), nil) end)
	withGui({ genericRep = rep({ Initialize = {} }) }, function() T.eq(ns.initialize(), nil) end)
	withGui(nil, function() T.eq(ns.initialize(), nil) end)
	withGui({ genericRep = { find = function() error("no rep") end } }, function() T.eq(ns.initialize(), nil) end)
end)

local CASES = {
	{ "features/era_and_region/notice.script", { kind = "era", region = "europe", decade = 1910 } },
	{ "features/era_and_region/notice.script", { kind = "region", region = "japan" } },
	{ "features/era_and_region/notice.script", { kind = "change", from = "europe", to = "japan", year = 1923, years = 5 } },
	{ "features/industry_unlock/notice.script", { cargo = "Tools", cargoId = 999, town = "Leeds", level = 9 } },
	{ "features/industry_unlock/notice.script", { cargo = "Vehicles", last = true } },
	{ "features/strawberries/notice.script", { kind = "born", demand = "a", near = "b" } },
	{ "features/strawberries/notice.script", { kind = "moved", near = "b" } },
	{ "features/strawberries/notice.script", { kind = "demand", demand = "a", near = "b" } },
	{ "core/restart_notice.script", { load = "b2", core = "b1" } },
}

T.test("notices: era_and_region, industry_unlock, strawberries and restart ring Initialize at VolumeType.Notification", function()
	for _, c in ipairs(CASES) do
		local build = T.mock.useFn("hummer_age_of_mobility::/" .. c[1] .. "@build")
		for _, lang in ipairs({ "en", "ja" }) do
			local played = {}
			local sound = {
				VolumeType = { Default = "DEFAULT", Notification = "NOTIFICATION" },
				playRandomSoundEffect = function(paths, volume) played[#played + 1] = { paths, volume } end,
			}
			withGui({ genericRep = rep({ Initialize = INIT }), sound = sound }, function()
				local d = build(c[2], lang)
				T.truthy(d and d.title, c[1] .. " " .. tostring(c[2].kind) .. ": a notice")
				T.eq(d.soundOnMount, INIT, c[1] .. " " .. tostring(c[2].kind))
				vanillaMount(d, sound)
			end)
			T.eq(#played, 1, c[1])
			T.eq(played[1][1][1], INIT[1]); T.eq(played[1][2], "NOTIFICATION")
		end
	end
end)

T.test("notices: without the sound resource still shown, without soundOnMount, no error", function()
	for _, c in ipairs(CASES) do
		local build = T.mock.useFn("hummer_age_of_mobility::/" .. c[1] .. "@build")
		withGui({ genericRep = rep(nil) }, function()
			local d = build(c[2], "en")
			T.truthy(d and d.title, c[1]); T.eq(d.soundOnMount, nil, c[1])
		end)
		withGui(nil, function()
			local d = build(c[2], "en")
			T.truthy(d and d.title, c[1]); T.eq(d.soundOnMount, nil, c[1])
		end)
	end
end)

T.test("restart notice: core/notice_sound not loadable (added by an update while running): shown, silent, no error", function()
	local realRequire = require
	_G.require = function(name)
		if name == "hummer_age_of_mobility::/core/notice_sound.lua" then error("module not found: " .. name) end
		return realRequire(name)
	end
	local ok, err = pcall(function()
		withGui({ genericRep = rep({ Initialize = INIT }) }, function()
			local build = T.mock.useFn("hummer_age_of_mobility::/core/restart_notice.script@build")
			local d = build({ load = "b2", core = "b1" }, "en")
			T.truthy(d and d.title and d.description:find("b2", 1, true), "shown")
			T.eq(d.soundOnMount, nil)
			local use = T.mock.useFn("hummer_age_of_mobility::/core/restart_notice.script@useDataState")
			T.truthy(use({ load = "b2" }).title)
		end)
	end)
	_G.require = realRequire
	if not ok then error(err, 0) end
end)
