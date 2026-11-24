-- The mod's own pollution factors for industries, in place of the vanilla
-- greenify (D-20261115-49, D-20261116-49, D-20261116-51). The vanilla
-- emissions update sets every industry's EMISSION_EMITTER to its model's
-- noise and pollution times ecoFactor, and takes ecoFactor from the
-- greenify records in its state (emissions.script.tl L184-196). This
-- feature wraps that update at load (loadGameScript modifier,
-- emission_factors/wrap.lua) and hands it a state that holds the mod's
-- factors instead (emission_factors/factors.lua):
--   - an industry greenified before emits as before it was greenified
--     (the record stays in the save; switched off, it counts again);
--   - an industry with factor f emits f times its vanilla value (noise
--     too: vanilla's ecoFactor scales both); f = 1 is vanilla.
-- The town pollution rating (town_util) is not touched. While on, the
-- greenify tool is hidden too (greenify_off's isDisabledFn, match.lua
-- hideTool), also with greenify_off off: a permit spent on it would buy
-- nothing ("disable the company reward greenify itself", D-20261115-49).
-- The vanilla industry window, its notices and Industry Pollution Display
-- read the real records and may still show an industry as green.
--
-- Industries without a measure have factor 1; pollution control
-- (industry_upgrades, in factors.SOURCES) writes its factors with
-- factors.set into its own slice (whether output upgrades use the factor
-- too is open). The test setting puts 0.5 or 1.5 on one
-- industry to check the wrapper in game (docs/emission_factors_ingame.md).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local wrap = require "hummer_age_of_mobility::/features/emission_factors/wrap.lua"
local factors = require "hummer_age_of_mobility::/features/emission_factors/factors.lua"
local test = require "hummer_age_of_mobility::/features/emission_factors/test_setting.lua"
local greenify = require "hummer_age_of_mobility::/features/greenify_off/match.lua"
local devTests = require "hummer_age_of_mobility::/features/dev_tests/switch.lua"

local F = {}

F.id = "emission_factors"
F.name = { ja = "公害の係数（緑化の効果を無効化）", en = "Pollution factors (no greenify effect)" }
F.description = {
	ja = "産業の公害・騒音をバニラの計算に MOD の係数を掛けて決めます。バニラの緑化の効果（80%削減）は使わないので、緑化済みの産業も元の公害に戻ります。係数は産業のアップグレード（公害対策）が決め、対策のない産業は1（緑化以外はバニラと同じ値）。緑化のツールも（「産業の緑化を無効化」がオフでも）報酬とメニューから外します。バニラの産業の窓などは緑化のアイコンを出し続けることがありますが、公害は元の値に戻っています。オフならバニラどおり緑化が有効になります。",
	en = "Industries' pollution and noise follow the vanilla calculation times the mod's factors. The vanilla greenify effect (80% less) is not used, so industries greenified before pollute as they did. The factors come from the industry upgrades (pollution control); an industry without a measure has 1 (apart from greenify, the values are vanilla's). The greenify tool is removed from the rewards and the menu too (even with \"No industry greenify\" off). The vanilla industry window and others may keep showing the greenify icon, but the pollution is back to its old value. Off: greenify works as in vanilla.",
}
F.defaultEnabled = true

F.params = test.params()

F.modifiers = {
	loadGameScript = function(fileName, script, ctx)
		local out, what, ref = wrap.patch(fileName, script)
		if what == "wrapped" then
			ctx.log.info("wrapped " .. tostring(fileName) .. ": updateScript -> " .. wrap.OWN_UPDATE)
		elseif what == "foreign" then
			ctx.log.warn("not wrapped " .. tostring(fileName) .. ": another mod's updateScript " .. tostring(ref) ..
				" (greenify keeps working, factors are not applied)")
		end
		return out
	end,
	loadGameRes = function(fileName, res, ctx)
		return greenify.hideTool(fileName, res, ctx.log)
	end,
}

------------------------------------------------------------------------
-- the monthly line
------------------------------------------------------------------------

-- the summed EMISSION_EMITTER of an industry's construction, as the vanilla
-- update writes it (every subconstruction with an emitter); nil when it
-- cannot be read
local function emitted(industry)
	local ok, pollution, noise, n = pcall(function()
		local con = api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(industry)
		local c = api.engine.getComponent(con, api.type.ComponentType.CONSTRUCTION)
		local p, q, k = 0, 0, 0
		for _, sub in ipairs(engine.vec(c and c.subconstructions)) do
			local em = engine.getComp(sub, api.type.ComponentType.EMISSION_EMITTER)
			if em then
				p, q, k = p + (tonumber(em.pollutionPower) or 0), q + (tonumber(em.noisePower) or 0), k + 1
			end
		end
		return p, q, k
	end)
	if not ok then return nil end
	return pollution, noise, n
end

local function isIndustry(e)
	return engine.exists(e) and engine.getComp(e, api.type.ComponentType.INDUSTRY) ~= nil
end

-- a few industry numbers and names to pick a test target from
local function someIndustries(max)
	local ok, list = pcall(engine.entitiesWith, api.type.ComponentType.INDUSTRY)
	if not ok then return "unreadable" end
	local out = {}
	for i = 1, math.min(max, #list) do out[#out + 1] = tostring(list[i]) .. " " .. engine.nameOf(list[i]) end
	return #list .. " industries, e.g. " .. table.concat(out, ", ")
end

local function report(ctx, month)
	local map, why = wrap.collect(ctx.options, devTests.on(ctx))
	local n = 0
	for _ in pairs(map) do n = n + 1 end
	local em = factors.readScriptState(factors.EMISSIONS_GS)
	local levels = em and em.ecoLevels or nil
	local green = factors.countGreenified(levels)
	local records, ids = 0, {}
	for e in pairs(type(levels) == "table" and levels or {}) do
		records = records + 1
		if #ids < 5 then ids[#ids + 1] = tostring(e) end
	end
	table.sort(ids)
	ctx.log.info(string.format("month %d: industries with a factor ~= 1: %d; vanilla greenify ignored: %d (records %d%s)%s",
		month, n, green, records, #ids > 0 and (", e.g. " .. table.concat(ids, " ")) or "",
		why and ("; mod data unreadable: " .. why) or ""))
	ctx.log.over("industries with a factor", n, wrap.MANY_FACTORS)
	local target, tf = test.target(ctx.options, devTests.on(ctx))
	if target then
		if isIndustry(target) then
			local p, q, k = emitted(target)
			ctx.log.info(string.format("test %d (%s): factor %s, emitters %s pollutionPower %s noisePower %s (vanilla x%s)",
				target, engine.nameOf(target), tostring(tf), tostring(k), tostring(p), tostring(q), tostring(map[target] or 1)))
		else
			ctx.log.info("test " .. target .. ": no such industry; " .. someIndustries(5))
		end
	end
end

-- per worker: the month this worker last looked at (the record is s.month)
local checkedMonth

F.gameScript = {
	stateVersion = 1,
	-- emissionFactors: { [tostring(industry)] = f } (factors.KEY), kept
	-- empty: this feature is not in factors.SOURCES, the upgrades write
	-- their own. month: the last monthly line.
	init = function(_ctx)
		return { emissionFactors = {} }
	end,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		local okY, yMs = pcall(api.util.getDefaultYearDuration)
		yMs = okY and tonumber(yMs) or nil
		if now == nil or yMs == nil or yMs <= 0 then return end
		local month = math.floor(now / (yMs / 12))
		if checkedMonth == month then return end
		checkedMonth = month
		local s = ctx.state:get()
		if s.month == month or ctx.state:broken() then return end
		report(ctx, month)
		s.month = month
		ctx.state:set(s)
	end,
	-- the factors stay in the save, unused: the wrapper is not installed
	-- when the feature is off. Cleared so that switching on again later
	-- starts from what the upgrades then write.
	onDisable = function(ctx)
		checkedMonth = nil
		ctx.state:set({ emissionFactors = {} })
	end,
}

return F
