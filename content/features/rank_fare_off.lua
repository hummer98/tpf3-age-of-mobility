-- Removes the company-rank fare correction. company_growth.script's update
-- recomputes companyState.ticketPriceMultiplier from
-- company_growth_config.res every time it runs, and
-- company_progression_util returns no multiplier when
-- ticketPriceMultiplierAtMaxLevel is nil or 1. So setting it to 1 also
-- clears the multiplier of an existing save on the next update; nothing has
-- to be stored or undone in the save.
--
-- Why postRunFn and not a modifier: no addModifier kind loads generic .res
-- files, and base's own postRunFn writes this field from the
-- "advancedOptions.inflationFactor" setting anyway, so only a later
-- postRunFn wins. The setting is then free, and core/price_index.lua reads
-- it as the speed of the price and wage indices (D-20261117-05); the
-- texts say so. Never from runFn: genericRep there froze the simulation
-- (2026-11-15).

local res = require "hummer_age_of_mobility::/core/res.lua"

local F = {}

F.id = "rank_fare_off"
F.name = { ja = "ランクによる運賃補正をなくす", en = "No rank fare correction" }
F.description = {
	ja = "会社ランクに応じて運賃が変わる補正（company_growth_config の ticketPriceMultiplierAtMaxLevel）を 1 にし、どのランクでも同じ運賃にします。バニラはこの減額の強さをゲームプレイ設定「インフレ」で決めますが、「物価指数と人件費指数」がオンなら、AoM ではこの設定の意味が変わり、物価と賃金の上がる速さになります。この機能をオフにすると、設定はバニラのランクによる減額と AoM の伸びの両方に効きます。",
	en = "Sets the company-rank fare correction (company_growth_config ticketPriceMultiplierAtMaxLevel) to 1, so fares are the same at every rank. Vanilla sets the strength of this cut with the gameplay setting \"Inflation\"; with \"Price and wage indices\" on, that setting means something else in AoM: the speed at which prices and wages rise. With this feature off, the setting drives both vanilla's rank-based cut and AoM's growth.",
}
F.defaultEnabled = true

-- the name base uses; the scan in res.find matches any name containing
-- NEEDLE (company_growth_config.res, ...res.lua, ::/...res)
local RES = "::/game_mechanics/company/company_growth_config.res"
local NEEDLE = "game_mechanics/company/company_growth_config.res"

-- The data table with the field set to 1, or nil + reason when nothing is
-- to be written (data is not a table: nothing known to patch).
local function patch(data)
	if type(data) ~= "table" then return nil, "data is " .. type(data) end
	local old = data.ticketPriceMultiplierAtMaxLevel
	data.ticketPriceMultiplierAtMaxLevel = 1
	return data, old
end

function F.postRunFn(ctx)
	local rep = res.genericRep()
	if not rep then
		ctx.log.warn("api.res.genericRep missing, fare correction left as is")
		return
	end
	local id = res.find(rep, RES, NEEDLE)
	if id == nil then
		ctx.log.warn(RES .. " not found, fare correction left as is")
		return
	end
	local r = rep.get(id)
	local data, old = patch(r and r.data)
	if data == nil then
		ctx.log.warn(RES .. ": " .. tostring(old) .. ", fare correction left as is")
		return
	end
	-- the same write base does (config_util.changeScriptConfig)
	r:setData(data)
	-- old is what base's postRunFn wrote from advancedOptions.inflationFactor
	-- (when base ran first): the log shows the setting being overridden
	ctx.log.info("ticketPriceMultiplierAtMaxLevel " .. tostring(old) .. " -> 1 (inflation factor setting overridden)")
end

return F
