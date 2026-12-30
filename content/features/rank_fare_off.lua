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
	ja = table.concat({
		"会社のランクが上がっても、運賃が下がらないようにします。",
		"「物価指数と人件費指数」を使うときは、オンにしてください。",
		"オフだと、「インフレ」の設定が、運賃の減額と物価の両方に効きます。",
	}, "\n"),
	en = table.concat({
		"Keeps fares from falling as the company rank rises.",
		"Switch this on when you use \"Price and wage indices\".",
		"When off, \"Inflation\" sets both the fare cut and the rise in prices.",
	}, "\n"),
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
