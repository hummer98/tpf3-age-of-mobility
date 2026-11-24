-- How fast the base game extends industries on its own (D-20261118-23,
-- which revises D-20261115-26: the extension was stopped, and is vanilla's
-- by default again now that industries have pollution control). The
-- setting picks industries_config.res data.extendTimeSpanYears: same as
-- vanilla (0.5, the default: the config is not touched, so another mod's
-- value stays), slow (1), very slow (2) or stop (0).
--
-- The id keeps its old name (industry_auto_extend_off): it is the key of
-- the switch in the mod params a save holds, and the AoM window and the
-- industry window find the feature by it. A save made before the speed
-- setting has no "speed" param, so it reads as the default, the same as
-- vanilla, whatever the switch said before (decided so in D-20261118-23:
-- the new default for every save).
--
-- The base industries script (game_mechanics/industries/industries.script.tl
-- 161-166) computes extendIndustryTickInterval from extendTimeSpanYears and
-- returns before any extension when it is <= 0. Closure is handled before
-- that check, so it keeps working. A large value does not stop it: the
-- check is updateCount % interval == entityId % interval, which still fires
-- once per industry and interval, so "stop" writes exactly 0; 1 and 2 only
-- give every industry its chance half or a quarter as often.
-- baseConfig.economy.industryDevelopment.extendTimeSpan is left alone: it is
-- unknown whether C++ still reads it.

local res = require "hummer_age_of_mobility::/core/res.lua"
local speed = require "hummer_age_of_mobility::/features/industry_auto_extend_off/speed.lua"

local F = {}

F.id = "industry_auto_extend_off"
F.name = { ja = "産業の自動拡張の速さ", en = "Industry auto-extension speed" }
F.description = {
	ja = "よく運ばれる産業がバニラで自動的に拡張される速さを選びます。初期設定はバニラと同じで、ゲームの値を変えません。「止める」にすると自動で拡張しなくなり、育てるのは増産と在庫の増強だけになります。オフにしたときもバニラと同じです。閉鎖はどの設定でも起きます。",
	en = "Picks how fast vanilla extends well-served industries on its own. The default is the same as vanilla and changes nothing in the game. With \"Stop\", industries do not extend on their own and grow only through the output boost and storage. Switched off, it is the same as vanilla too. Closures happen with every setting.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "speed",
		name = { ja = "速さ", en = "Speed" },
		tooltip = {
			ja = "バニラは、よく運ばれる産業に0.5年ごとに拡張の機会を与えます（確率で1レベル上がる）。その間隔を選びます。",
			en = "Vanilla gives a well-served industry a chance to extend (one level up, by chance) every 0.5 years. This picks that interval.",
		},
		values = {
			{ value = speed.VANILLA, ja = "バニラと同じ（0.5年ごと）", en = "Same as vanilla (every 0.5 years)" },
			{ value = 1, ja = "ゆっくり（1年ごと）", en = "Slow (every year)" },
			{ value = 2, ja = "とてもゆっくり（2年ごと）", en = "Very slow (every 2 years)" },
			{ value = 0, ja = "止める", en = "Stop" },
		},
		default = 1,
	},
}

local RES_NAME = "::/game_mechanics/industries/industries_config.res"
-- for the scan in res.find when find misses the exact name; a mod may ship
-- it under its own prefix
local NEEDLE = "industries_config.res"

-- the config with extendTimeSpanYears = years and every other field kept,
-- plus the old value; nil when there is no table to patch
local function patch(data, years)
	if type(data) ~= "table" then return nil end
	local out = {}
	for k, v in pairs(data) do out[k] = v end
	out.extendTimeSpanYears = years
	return out, data.extendTimeSpanYears
end

-- genericRep is touched here, never in runFn (simulation froze, 2026-11-15)
function F.postRunFn(ctx)
	local years = speed.years(ctx.options)
	if years == nil then
		-- same as vanilla: not even read, so nothing another mod did is undone
		ctx.log.info("speed same as vanilla, industries_config.res not touched")
		return
	end
	local rep = res.genericRep()
	if not rep then
		ctx.log.warn("api.res.genericRep missing, automatic extension left as is")
		return
	end
	local id = res.find(rep, RES_NAME, NEEDLE)
	if id == nil then
		ctx.log.warn("industries_config.res not found, automatic extension left as is")
		return
	end
	local r = rep.get(id)
	local data, old = patch(r and r.data, years)
	if data == nil then
		ctx.log.warn("industries_config.res has no data, left as is")
		return
	end
	-- the same write base does (config_util.changeScriptConfig)
	r:setData(data)
	-- once per load: shows in stdout.txt whether it took effect
	ctx.log.info("extendTimeSpanYears " .. tostring(old) .. " -> " .. tostring(years))
end

return F
