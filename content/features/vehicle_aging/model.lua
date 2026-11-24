-- The arithmetic of vehicle_aging, without engine calls (the tests run it
-- as it runs in game).
--
-- Ages are in game time (ms), the unit of the parts' purchaseTime and of
-- vanilla's lifespan check (gui/line_vehicle_mgmt/vehicle_util.tl:
-- getLifespan = metadata.maintenance.lifespan * 1000, compared with
-- purchaseTime against GAME_TIME.gameTime). The ramp after the lifespan is
-- given in years and turned into game time with the default year duration,
-- as base does for loans (finance/loan_util.tl).
local M = {}

-- the vehicle window -> GUI script (fireGuiScriptEvent; subscribed in the
-- game script so it reaches guiHandleEvent): { entity } -> { aging = the
-- card's data (M.vehicleView), f } and vehicle_lifespans' { rail }
M.EV_READ = "vehicle_aging.read"
-- GUI script -> react: the vehicle window reads again
M.EV_TICK = "vehicle_aging.tick"
M.UI_ID = "hummer_age_of_mobility"

-- f is rounded up to this step before it is used: a vehicle's modifiers
-- then change every ramp/20 at most (6 months for 10 years) and not every month
-- (D-20261116-62: "only the vehicles that changed get a command"). Up, so
-- a vehicle just past its lifespan already shows a small surcharge instead
-- of "past its lifespan, +0%".
M.STEP = 0.05
-- two scales closer than this are the same (the engine keeps floats)
M.EPS = 1e-4

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- 0 before the lifespan is over, rising linearly to 1 at rampMs after it,
-- 1 from then on.
function M.ageFactor(overMs, rampMs)
	overMs, rampMs = num(overMs), num(rampMs)
	if not overMs or overMs <= 0 then return 0 end
	if not rampMs or rampMs <= 0 then return 1 end
	return math.min(1, overMs / rampMs)
end

-- one part: purchase time and lifespan in game ms; nil when either is
-- unknown (a model without a lifespan ages never)
function M.partFactor(purchaseMs, lifespanMs, nowMs, rampMs)
	purchaseMs, lifespanMs, nowMs = num(purchaseMs), num(lifespanMs), num(nowMs)
	if not purchaseMs or not lifespanMs or lifespanMs <= 0 or not nowMs then return nil end
	return M.ageFactor(nowMs - (purchaseMs + lifespanMs), rampMs)
end

function M.quantize(f)
	f = num(f) or 0
	if f <= 0 then return 0 end
	-- 0.15 / 0.05 is 2.9999999999999996: no step up for that
	local steps = math.ceil(f / M.STEP - 1e-9)
	return math.min(1, steps * M.STEP)
end

-- The consist's factor: the mean of its parts' factors (D-20261116-62:
-- "部品ごとの超過割合の平均"), parts without a lifespan left out, rounded
-- up to M.STEP. parts: { { purchase = ms, lifespan = ms }, ... }.
-- Second result: the raw mean; third: how many parts counted.
function M.vehicleFactor(parts, nowMs, rampMs)
	local sum, n = 0, 0
	for _, p in ipairs(type(parts) == "table" and parts or {}) do
		local f = type(p) == "table" and M.partFactor(p.purchase, p.lifespan, nowMs, rampMs) or nil
		if f then
			sum, n = sum + f, n + 1
		end
	end
	if n == 0 then return 0, 0, 0 end
	local mean = sum / n
	return M.quantize(mean), mean, n
end

-- the scale at factor f for a maximum of max (1 + (max - 1) f)
function M.scale(f, max)
	f, max = num(f) or 0, num(max) or 1
	return 1 + (max - 1) * f
end

local function round(x, d)
	local m = 10 ^ (d or 4)
	return math.floor(x * m + 0.5) / m
end
M.round = round

local function same(a, b)
	return a ~= nil and b ~= nil and math.abs(a - b) < M.EPS
end
M.same = same

-- What one vehicle's noise and pollution scales become.
--   rec   what this feature last wrote ({ k, p, n, m }: the multiplier it
--         put on both noise and pollution, the scales written, the month
--         written) or nil. Kept small: one per aged vehicle in the save.
--   cur   the vehicle's modifiers now ({ pollutionScale, noiseScale })
--   f     the vehicle's factor now (quantized)
--   maxEm the emission maximum (the setting)
--   month the month of this pass
-- Returns nil when nothing is to be sent (the record stays as it is), else
-- { pollution, noise, rec = the new record (nil: forget the vehicle),
-- foreign = true when the scales were not those written last }.
--
-- Other mods' scales: the vehicle's scale divided by what this feature
-- multiplied in is the "base" anyone else set (1 in vanilla); the new
-- scale is that base x the new multiplier. When the scale is not the one
-- written last, someone else wrote it after this feature (or the engine
-- reset it), so it is taken as the base as it is: a mod that sets its own
-- value does not know about ours.
function M.plan(rec, cur, f, maxEm, month)
	local cp = num(cur and cur.pollutionScale) or 1
	local cn = num(cur and cur.noiseScale) or 1
	rec = type(rec) == "table" and rec or nil
	local baseP, baseN, foreign = cp, cn, false
	if rec then
		local k = num(rec.k) or 1
		if same(cp, num(rec.p)) and same(cn, num(rec.n)) and k > 0 then
			baseP, baseN = cp / k, cn / k
		else
			foreign = true
		end
	end
	local m = M.scale(f, maxEm)
	if f <= 0 then
		-- nothing to add: put back what we added, forget the vehicle
		if not rec then return nil end
		if foreign then return { rec = nil, foreign = true } end
		return { pollution = round(baseP), noise = round(baseN), rec = nil }
	end
	local p, n = round(baseP * m), round(baseN * m)
	if rec and not foreign and same(num(rec.k), m) then return nil end
	local out = { rec = { k = round(m), p = p, n = n, m = month }, foreign = foreign or nil }
	if not (same(p, cp) and same(n, cn)) then out.pollution, out.noise = p, n end
	return out
end

-- What to send when the feature is switched off: the scales without what
-- this feature multiplied in, or nil when the vehicle's scales are no
-- longer the ones written (someone else's since, or reset: ours are gone).
function M.restore(rec, cur)
	if type(rec) ~= "table" then return nil end
	local cp = num(cur and cur.pollutionScale)
	local cn = num(cur and cur.noiseScale)
	if not (same(cp, num(rec.p)) and same(cn, num(rec.n))) then return nil end
	local k = num(rec.k) or 1
	if k <= 0 then return nil end
	return { pollution = round(cp / k), noise = round(cn / k) }
end

-- The month's surcharge of one vehicle (positive money): its running cost
-- a year x (maintenance scale - 1) / 12. The running cost is what the
-- engine charges (getRunningCost: with price_index on, nominal x the price
-- index, written into the models; vehicle_aging.lua 3.).
function M.monthlyCharge(runningCostYear, f, maxMaint)
	local rc = num(runningCostYear)
	if not rc or rc == 0 then return 0 end
	local extra = math.abs(rc) * (M.scale(f, maxMaint) - 1) / 12
	if extra <= 0 then return 0 end
	return math.floor(extra + 0.5)
end

-- the bucket of the factor distribution in the log (1..4 for (0, .25],
-- (.25, .5], (.5, .75], (.75, 1]; nil for 0)
function M.bucket(f)
	f = num(f) or 0
	if f <= 0 then return nil end
	return math.min(4, math.max(1, math.ceil(f * 4 - 1e-9)))
end

-- "+35" for a maintenance scale of 1.35
function M.percentText(scale)
	return string.format("%d", math.floor((scale - 1) * 100 + 0.5))
end

-- "1.18" for an emission scale of 1.175 (2 decimals, trailing zeros off)
function M.scaleText(scale)
	local s = string.format("%.2f", scale):gsub("0+$", ""):gsub("%.$", "")
	return s
end

-- years as the card writes them: one decimal, a trailing ".0" dropped
local function yearsText(y)
	return (string.format("%.1f", y):gsub("%.0$", ""))
end
M.yearsText = yearsText

-- The vehicle window's card as data (vehicle_eow.script.lua lays it out,
-- after the UI design: the design draft's "3. 路線の窓・車両の窓",
-- D-20261117-12). info:
--   parts     partsOf's list ({ purchase, lifespan } in game ms)
--   now, yMs  game time and the year's length (ms)
--   ramp      the setting's years to the maximum
--   maint, em the setting's maximum scales (running cost, emissions)
-- tr(key): the feature's string, {n} filled by fill. Returns nil for a
-- vehicle none of whose parts has a lifespan (it never ages), else
--   { title, state = "aged", age, cost = { label, tooltip },
--     emission = { label, tooltip }, bar = { value, text, tooltip }, note }
--   { title, state = "young", note }
-- Past the lifespan, the age and lifespan shown are those of the part
-- furthest past it (a train with one old car must not read "22 years
-- (lifespan 30)"); "years left" is the first part's, where the surcharge
-- begins. The bar and the surcharges are the consist's factor (the parts'
-- mean, vehicleFactor), as billed.
function M.vehicleView(info, tr, fill)
	if type(info) ~= "table" then return nil end
	local now, yMs = num(info.now), num(info.yMs)
	if not now or not yMs or yMs <= 0 then return nil end
	local ramp = num(info.ramp) or 10
	local oldest, left, n = nil, nil, 0
	for _, p in ipairs(type(info.parts) == "table" and info.parts or {}) do
		local buy, life = type(p) == "table" and num(p.purchase) or nil, type(p) == "table" and num(p.lifespan) or nil
		if buy and life and life > 0 then
			n = n + 1
			local l = buy + life - now
			if not left or l < left then left, oldest = l, { age = now - buy, life = life } end
		end
	end
	if n == 0 then return nil end
	local f = M.vehicleFactor(info.parts, now, ramp * yMs)
	local out = { title = tr("card_title") }
	if f <= 0 then
		out.state = "young"
		out.note = fill(tr("card_left"), tostring(math.max(1, math.ceil(left / yMs - 1e-9))))
		return out
	end
	out.state = "aged"
	out.age = fill(tr("card_age"), tostring(math.floor(oldest.age / yMs + 1e-9)), yearsText(oldest.life / yMs))
	out.cost = { label = "+" .. M.percentText(M.scale(f, info.maint)) .. "%", tooltip = tr("card_cost_tip") }
	out.emission = { label = "+" .. M.percentText(M.scale(f, info.em)) .. "%", tooltip = tr("card_emission_tip") }
	out.bar = {
		value = f,
		text = fill(tr("card_bar"), yearsText(f * ramp), yearsText(ramp)),
		tooltip = fill(tr("card_bar_tip"), yearsText(ramp), M.percentText(M.scale(1, info.maint)), M.percentText(M.scale(1, info.em))),
	}
	out.note = tr("card_renew")
	return out
end

return M
