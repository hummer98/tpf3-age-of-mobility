-- The arithmetic of vehicle_aging, without engine calls (the tests run it
-- as it runs in game).
--
-- Ages are in game time (ms), the unit of the parts' purchaseTime and of
-- vanilla's lifespan check (gui/line_vehicle_mgmt/vehicle_util.tl:
-- getLifespan = metadata.maintenance.lifespan * 1000, compared with
-- purchaseTime against GAME_TIME.gameTime). The time past the lifespan is
-- turned into years with the default year duration, as base does for
-- loans (finance/loan_util.tl).
local number = require "hummer_age_of_mobility::/core/number.lua"

local M = {}

-- the vehicle window -> GUI script (fireGuiScriptEvent; subscribed in the
-- game script so it reaches guiHandleEvent): { entity } -> { aging = the
-- card's data (M.vehicleView), y, yRaw, cost, pollution, noise, charge,
-- entry, billed } and vehicle_lifespans' { rail }
M.EV_READ = "vehicle_aging.read"
-- GUI script -> react: the vehicle window reads again
M.EV_TICK = "vehicle_aging.tick"
M.UI_ID = "hummer_age_of_mobility"

-- The years past the lifespan are rounded up to this step before they are
-- used: a vehicle's entry then changes twice a year at most and not every
-- month (D-20261116-62: "only the vehicles that changed get a command";
-- the grain of the old 0.05 of a 10-year ramp). Up, so a vehicle just
-- past its lifespan already shows a small surcharge instead of "past its
-- lifespan, +0%".
M.STEP_YEARS = 0.5
-- two scales closer than this are the same (the engine keeps floats)
M.EPS = 1e-4

-- The penalties past the lifespan (D-20261215-07, replacing the maxima of
-- D-20261116-62): the running cost rises by costPerYear for every year
-- past it and never stops ("費用は天井無し"); pollution rises linearly to
-- pollutionMax over pollutionYears and noise to noiseMax over noiseYears,
-- and both stay there ("騒音は早期に頭打ち", "公害は倍ぐらい").
M.RATES = { costPerYear = 0.03, pollutionMax = 2, pollutionYears = 10, noiseMax = 1.25, noiseYears = 5 }

-- The rates in use, for the game script, the vehicle window, the readout
-- and the AoM window alike. Fixed: no settings (the player's answer "A",
-- 2026-12-15). A copy, so no caller changes M.RATES.
function M.rates()
	local r = {}
	for k, v in pairs(M.RATES) do r[k] = v end
	return r
end

local function num(v)
	v = tonumber(v)
	if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
	return v
end

-- one part: the years past its lifespan (0 before it, no upper bound);
-- nil when its purchase time or lifespan is unknown (a model without a
-- lifespan ages never)
function M.partOverYears(purchaseMs, lifespanMs, nowMs, yearMs)
	purchaseMs, lifespanMs, nowMs, yearMs = num(purchaseMs), num(lifespanMs), num(nowMs), num(yearMs)
	if not purchaseMs or not lifespanMs or lifespanMs <= 0 or not nowMs or not yearMs or yearMs <= 0 then return nil end
	local over = (nowMs - (purchaseMs + lifespanMs)) / yearMs
	return over > 0 and over or 0
end

-- y rounded up to M.STEP_YEARS (0 and below: 0)
function M.quantizeYears(y)
	y = num(y) or 0
	if y <= 0 then return 0 end
	-- 1.5 / 0.5 is not to step up for a float's last bit
	return math.ceil(y / M.STEP_YEARS - 1e-9) * M.STEP_YEARS
end

local function ages(p)
	return type(p) == "table" and num(p.purchase) ~= nil and (num(p.lifespan) or 0) > 0
end

-- The parts a consist ages by (D-20261128-10: "動力車両のみに変更で"): its
-- powered parts (p.powered true: an engine with power in the model). A
-- consist runs as one in vanilla, so its wagons cannot be renewed on
-- their own; counted in, a long freight train's mean hardly moved when its
-- locomotive was replaced. All parts, as before, when a part's powered is
-- unknown (nil: the model could not be read) or no powered part has a
-- lifespan (wagons only, or a locomotive model without one): the safe
-- side, the consist still ages (vehicle_lifespans gives unpowered rail
-- and tram models the rail years, as the locomotives, so its wagons age
-- at the same pace). A single vehicle (bus, ship, plane) is its own
-- powered part, so its value is the same either way.
-- (agingParts with the reason: whether the list was narrowed to the
-- powered parts, and why not; displayPart needs to tell the two apart)
local function aging(parts)
	parts = type(parts) == "table" and parts or {}
	local powered = {}
	for _, p in ipairs(parts) do
		if type(p) ~= "table" then return parts, false, "powered unknown" end
		local pw = p.powered
		if pw == nil then return parts, false, "powered unknown" end
		if pw == true and ages(p) then powered[#powered + 1] = p end
	end
	if #powered == 0 then return parts, false, "no powered part with a lifespan" end
	return powered, true
end

function M.agingParts(parts)
	return (aging(parts))
end

-- The part of list whose lifespan ends first: the smallest purchase +
-- lifespan (the same instant for all parts, so no clock is needed), the
-- first on a tie; parts without a purchase or lifespan left out. nil for
-- none. The card's bar (vehicleView) and the age in vanilla's windows
-- (displayPart) both take their part from here, so the two cannot differ.
function M.endingPart(list)
	local best, ends = nil, nil
	for _, p in ipairs(type(list) == "table" and list or {}) do
		local buy, life = type(p) == "table" and num(p.purchase) or nil, type(p) == "table" and num(p.lifespan) or nil
		if buy and life and life > 0 then
			local e = buy + life
			if not ends or e < ends then ends, best = e, p end
		end
	end
	return best
end

-- where a part sits in the consist (1-based), nil when not in it
local function indexOf(parts, part)
	for i, p in ipairs(parts) do
		if p == part then return i end
	end
	return nil
end

-- The part whose age vanilla's windows show with this feature on
-- (D-20261216-12, age_display.lua): the card's bar part, but only when
-- the consist could be narrowed to its powered parts. { purchase,
-- lifespan, index, model }, or nil and why ("not readable", "powered
-- unknown", "no powered part with a lifespan"): then vanilla's own answer
-- (its oldest part) stays, as a consist the card cannot tell apart is
-- not one this feature can speak for.
function M.displayPart(parts)
	if type(parts) ~= "table" or parts[1] == nil then return nil, "not readable" end
	local list, narrowed, why = aging(parts)
	if not narrowed then return nil, why end
	local p = M.endingPart(list)
	if not p then return nil, "no powered part with a lifespan" end
	return { purchase = num(p.purchase), lifespan = num(p.lifespan), index = indexOf(parts, p), model = p.model }
end

-- Vanilla's own choice, written out for the readout (gui/line_vehicle_mgmt/
-- vehicle_util.tl getMinPurchaseTimeAndLifespan, build 40462): the part
-- bought first, the shorter lifespan on a tie, the lifespan as the model
-- has it (rawLifespan: a placeholder's 1 s too). { purchase, lifespan,
-- index, model }; nil when a part cannot be read. Not used to answer
-- vanilla's callers (they get vanilla's function itself): only to show
-- what vanilla would have shown.
function M.vanillaPart(parts)
	if type(parts) ~= "table" or parts[1] == nil then return nil end
	local best, bi, bp, bl
	for i, p in ipairs(parts) do
		if type(p) ~= "table" then return nil end
		local buy = num(p.purchase)
		if not buy then return nil end
		-- a model without a lifespan reads 0 here; vanilla would read the
		-- model's own value (or fail)
		local life = num(p.rawLifespan) or 0
		if not best or buy < bp or (buy == bp and life < bl) then best, bi, bp, bl = p, i, buy, life end
	end
	return { purchase = bp, lifespan = num(best.rawLifespan), index = bi, model = best.model }
end

-- the readout's display (vehicle_aging/readout.lua): { vanilla, aom, used
-- = "aom" | "vanilla", why }
function M.displayReadout(parts)
	local aom, why = M.displayPart(parts)
	return { vanilla = M.vanillaPart(parts), aom = aom, used = aom and "aom" or "vanilla", why = (not aom) and why or nil }
end

-- The consist's years past the lifespan, y: the mean of its ageing parts'
-- (M.agingParts; D-20261116-62: the mean of the parts, D-20261128-10: the
-- powered parts), parts without a lifespan left out, rounded up to
-- M.STEP_YEARS. No part is capped: the running cost has no cap, so one
-- part far past its lifespan pulls the mean up as far.
-- parts: { { purchase = ms, lifespan = ms, powered }, ... }. Second result:
-- the raw mean; third: how many parts counted. The bill, the entry and the
-- vehicle window's card all take this one y, so what is shown is what is
-- billed.
function M.overYears(parts, nowMs, yearMs)
	local sum, n = 0, 0
	for _, p in ipairs(M.agingParts(parts)) do
		local y = type(p) == "table" and M.partOverYears(p.purchase, p.lifespan, nowMs, yearMs) or nil
		if y then
			sum, n = sum + y, n + 1
		end
	end
	if n == 0 then return 0, 0, 0 end
	local mean = sum / n
	return M.quantizeYears(mean), mean, n
end

local function rate(r, k)
	return num(type(r) == "table" and r[k] or nil) or M.RATES[k]
end

-- the running cost's scale at y years past: 1 + costPerYear y, no cap
function M.costScale(y, r)
	y = math.max(0, num(y) or 0)
	return 1 + rate(r, "costPerYear") * y
end

-- 1 + (max - 1) min(1, y / years): linear up to max, then flat
local function capped(y, max, years)
	y = math.max(0, num(y) or 0)
	if years <= 0 then return y > 0 and max or 1 end
	return 1 + (max - 1) * math.min(1, y / years)
end

function M.pollutionScale(y, r)
	return capped(y, rate(r, "pollutionMax"), rate(r, "pollutionYears"))
end

function M.noiseScale(y, r)
	return capped(y, rate(r, "noiseMax"), rate(r, "noiseYears"))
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

-- The entry this feature keeps in vanilla's vehicle modifier table
-- (base content/vehicle/vehicle_modifier.script.tl). That script holds, per
-- vehicle, one { Modification = value } table per sender id and, whenever
-- one changes, writes the vehicle's four scales from all of them as
-- 1 + sum(value - 1) (makeVehicleSetModifiersCmd); a scale written by
-- anyone else is not read and goes at its next write (landmarks.script
-- writes when a vehicle's closest town changes, missions too). So this
-- feature sends its value as such an entry (the event "VehicleModifier" /
-- "ChangeModifier", as landmarks.script and the missions'
-- tasks/vehicle_util/vehicle_modifier.tl do) and never writes the scales
-- itself. An empty modifications table takes the entry out (the script
-- then writes the others' sum, or Modifiers.new() when none is left).
M.MODIFIER_ID = "hummer_age_of_mobility.vehicle_aging"

-- The entry's two values at y years past, each rounded to 4 decimals:
-- noise, pollution; nil for one with nothing to add (y 0, or a scale of 1).
function M.entryValues(y, r)
	y = num(y) or 0
	if y <= 0 then return nil, nil end
	local function v(x)
		x = round(x)
		return x > 1 + M.EPS and x or nil
	end
	return v(M.noiseScale(y, r)), v(M.pollutionScale(y, r))
end

-- The event's parameter (VehicleModifierChanger of base's
-- tealdef/vehicle/vehicle_modifier.d.tl): { entity, id, modifications }.
-- Noise and Pollution only: speed and comfort are not this feature's, and
-- a modification left out counts as 1 in vanilla's sum. A value nil or not
-- above 1 is left out; both left out: empty, the entry is taken out.
function M.changer(entity, noise, pollution)
	noise, pollution = num(noise), num(pollution)
	local mods = {}
	if noise and noise > 1 + M.EPS then mods.Noise = noise end
	if pollution and pollution > 1 + M.EPS then mods.Pollution = pollution end
	return { entity = entity, id = M.MODIFIER_ID, modifications = mods }
end

-- The month's surcharge of one vehicle (positive money): its running cost
-- a year x (cost scale - 1) / 12. The running cost is what the engine
-- charges (getRunningCost: with price_index on, nominal x the price index,
-- written into the models; vehicle_aging.lua 3.).
function M.monthlyCharge(runningCostYear, costScale)
	local rc = num(runningCostYear)
	if not rc or rc == 0 then return 0 end
	local extra = math.abs(rc) * ((num(costScale) or 1) - 1) / 12
	if extra <= 0 then return 0 end
	return math.floor(extra + 0.5)
end

-- The log's distribution of y: 1..4 for (0, 5], (5, 10], (10, 20] and
-- over 20 years; nil for 0. 5 and 10 close their buckets, as noise and
-- pollution reach their maxima there (with the rates as decided).
M.BUCKET_YEARS = { 5, 10, 20 }
function M.bucket(y)
	y = num(y) or 0
	if y <= 0 then return nil end
	for i, top in ipairs(M.BUCKET_YEARS) do
		if y <= top + 1e-9 then return i end
	end
	return #M.BUCKET_YEARS + 1
end

-- "+35" for a scale of 1.35
function M.percentText(scale)
	-- (1.025 - 1) x 100 is 2.4999...: a half is to round up all the same
	return string.format("%d", math.floor((scale - 1) * 100 + 0.5 + 1e-9))
end

-- "1.18" for a scale of 1.175 (2 decimals, trailing zeros off), in
-- lang (nil: the logs', the keys')
function M.scaleText(scale, lang)
	return number.short(scale, 2, lang)
end

-- years as the card writes them: one decimal, a trailing ".0" dropped,
-- in lang (nil: the logs', and the text keys made of it: aom_window
-- view.lua agingYearsKey)
local function yearsText(y, lang)
	return number.short(y, 1, lang)
end
M.yearsText = yearsText

-- The bar's value is held under this while the vehicle is still within
-- its lifespan (state "young"): at the very moment the age equals the
-- lifespan the ratio is 1, but the card is not yet the aged one, and a
-- full bar there would read as "past its lifespan" in blue.
M.YOUNG_MAX = 0.98

-- The bar's tooltip (D-20261216-15): the surcharges past the lifespan,
-- the same text before and past it, from the rates in use (r), so the
-- numbers cannot drift from what is billed. When the consist's years leave
-- parts out (M.agingParts narrowed it to the powered parts), a sentence
-- saying so follows on its own line (the tooltip does not wrap, and in one
-- line it was wider than the screen). Not for a consist that counts all its parts
-- (all powered, a single vehicle, powered unknown, no powered part with a
-- lifespan), where the sentence would be untrue.
function M.barTip(parts, r, tr, fill, lang)
	parts = type(parts) == "table" and parts or {}
	local s = fill(tr("card_bar_tip"), M.percentText(M.costScale(1, r)), yearsText(rate(r, "pollutionYears"), lang),
		M.percentText(rate(r, "pollutionMax")), yearsText(rate(r, "noiseYears"), lang), M.percentText(rate(r, "noiseMax")))
	if #M.agingParts(parts) < #parts then
		s = s .. "\n" .. tr("card_bar_tip_unpowered")
	end
	return s
end

-- The vehicle window's card as data (vehicle_eow.script.lua lays it out,
-- after the UI design: the design draft's "3. 路線の窓・車両の窓",
-- D-20261117-12, and the gauge of D-20261216-01). info:
--   parts     partsOf's list ({ purchase, lifespan, powered, model } in game ms)
--   now, yMs  game time and the year's length (ms)
--   rates     M.rates(...) (nil: M.RATES)
--   lang      the language, for the figures (core/number.lua)
-- tr(key): the feature's string, {n} filled by fill. Returns nil for a
-- vehicle none of whose parts has a lifespan (it never ages), else
--   { title, state = "aged", y, cost = { label, tooltip },
--     pollution = { label, tooltip }, noise = { label, tooltip },
--     bar = ..., note }
--   { title, state = "young", y = 0, bar = ... }
-- bar = { value, text, tooltip, age, lifespan, full, vehicle = { index,
-- model } }:
-- the age over the lifespan of one part (D-20261216-01: full at the end of
-- the lifespan, "28/35 years"; past it the text's age is at least the
-- lifespan rounded up), the part whose lifespan ends first (M.endingPart,
-- also the part vanilla's windows show: M.displayPart), i.e.
-- the one furthest past it once the consist is past (a train with one old
-- car must not read "22/30 years"). The age is in whole years and keeps
-- counting past the lifespan ("66/35 years"); full (value 1, yellow) once
-- the card is the aged one, so the bar turns with the surcharges. The
-- surcharges are the consist's y (the parts' mean, overYears), as billed
-- and sent. The part comes from the same parts as y (M.agingParts): an
-- old wagon behind a new locomotive must not fill the bar over no
-- surcharge. The tooltip tells the surcharges' rules (M.barTip,
-- D-20261216-15, replacing D-20261216-01 addendum 1's "no tooltip": the
-- one exception to D-20261126-22's single place in the AoM window).
function M.vehicleView(info, tr, fill)
	if type(info) ~= "table" then return nil end
	local now, yMs = num(info.now), num(info.yMs)
	if not now or not yMs or yMs <= 0 then return nil end
	local r = type(info.rates) == "table" and info.rates or M.rates()
	local parts = type(info.parts) == "table" and info.parts or {}
	local p = M.endingPart(M.agingParts(parts))
	if not p then return nil end
	local buy, life0 = num(p.purchase), num(p.lifespan)
	local first = { part = p, age = math.max(0, now - buy), life = life0 }
	-- where the part sits in the consist (agingParts may hand back a list
	-- of the powered parts only)
	local index = indexOf(parts, p)
	local y = M.overYears(parts, now, yMs)
	local out = { title = tr("card_title"), y = y }
	local aged = y > 0
	local age = math.floor(first.age / yMs + 1e-9)
	local life = first.life / yMs
	-- in hundredths: the window draws the card again whenever its data
	-- changes (vehicle_eow.script.lua refresh, every 2 s), and a raw ratio
	-- would change at every tick
	local ratio = math.floor(math.min(1, first.age / first.life) * 100 + 1e-9) / 100
	out.bar = {
		value = aged and 1 or math.min(ratio, M.YOUNG_MAX),
		-- past the lifespan the text's age is at least the lifespan rounded
		-- up: a full yellow bar must not read "17/17.5" (age 17.6, lifespan
		-- 17.5); whole lifespans read as before. bar.age stays the floored age
		text = fill(tr("card_bar"), tostring(aged and math.max(age, math.ceil(life - 1e-9)) or age), yearsText(life, info.lang)),
		tooltip = M.barTip(parts, r, tr, fill, info.lang),
		age = age,
		lifespan = round(life, 4),
		full = aged,
		vehicle = { index = index, model = type(first.part) == "table" and first.part.model or nil },
	}
	if not aged then
		out.state = "young"
		return out
	end
	out.state = "aged"
	out.cost = { label = "+" .. number.percent(M.percentText(M.costScale(y, r)), info.lang), tooltip = tr("card_cost_tip") }
	out.pollution = { label = "+" .. number.percent(M.percentText(M.pollutionScale(y, r)), info.lang), tooltip = tr("card_pollution_tip") }
	out.noise = { label = "+" .. number.percent(M.percentText(M.noiseScale(y, r)), info.lang), tooltip = tr("card_noise_tip") }
	out.note = tr("card_renew")
	return out
end

-- The card's bar as the read-only readout gives it (vehicle_aging/
-- readout.lua; docs/vehicle_aging_ingame.md): the same figures the
-- vehicle window shows, under the readout's names. nil for no bar.
function M.barReadout(bar)
	if type(bar) ~= "table" then return nil end
	return { age = bar.age, lifespan = bar.lifespan, ratio = bar.value, full = bar.full == true,
		vehicle = bar.vehicle, label = bar.text, tooltip = bar.tooltip }
end

return M
