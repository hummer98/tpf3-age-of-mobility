-- The upgrades' chosen cargo and its memory (D-20261120-26, U2). Two
-- upgrades pick their cargo from candidates: the boost's building material
-- (the first levels of groups A and C and of another mod's works,
-- boost.MATERIALS) and pollution control's four slots (pollution.TABLES,
-- added at the first, third, fifth and seventh step). The rules:
--   order   the boost first: its material is chosen without a look at
--           pollution control. Pollution control's slots pass over every
--           level's cargo of the boost (the material as the boost keeps
--           it, else as it would be chosen now), the industry's own cargo
--           and the earlier slots' (pollution.select), so they come out
--           the same whether the boost is fitted yet or not
--   own     the industry's own cargo is its vanilla stocks only (inputs,
--           outputs, a vanilla booster's), never what an upgrade added:
--           the order the upgrades were fitted in changes nothing
--   map     a candidate counts when some industry on the map makes it
--           (world.makers; the climate is not looked at). None made: the
--           first free one, asked and greyed on the card (D-20261117-43,
--           -56)
--   memory  what was chosen stays in the construction's params (KEYS, one
--           key each) until a rebuild changes that upgrade's level (the
--           game script, choiceParams, says when a level up chooses again);
--           the upgrade chosen later passes over what the other keeps (the
--           map may have changed in between)
-- The game script chooses (it sees the map; the construction script
-- cannot even tell the climate) and sends every key with the rebuild; the
-- construction script builds what the params hold and chooses for itself,
-- from the candidates of every climate only (pollution.EVERY_CLIMATE),
-- those every map makes from the start counted as made
-- (pollution.START_MADE), where they hold nothing (a rebuild not of ours).
--   older saves  (D-20261120-26, 「古い貨物のまま残す」) pollution control
--           built by the tables of before keeps that cargo as its choice:
--           the game script takes the stocks it was built with as the
--           slots' memory (industry_upgrades.lua, choiceParams), so a
--           rebuild of the boost leaves it as it is; only fitting the
--           measure again (taking it out first) chooses by the new tables.
--           A level up keeps it as any kept cargo (chosen again only when
--           nobody makes it any more and another is made).
-- Pure: no game API.
local pollution = require "hummer_age_of_mobility::/features/industry_upgrades/pollution.lua"
local boost = require "hummer_age_of_mobility::/features/industry_upgrades/boost.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"

local M = {}

-- The construction params the choices are kept in (short names, "bricks"),
-- undeclared: they travel with the construction through every rebuild, as
-- the stock test's params do. One for the boost's building material and
-- one for each of pollution control's slots (SLOT_KEYS[k]: slot k, added
-- at step pollution.SLOT_FROM[k]). New names: pollution.OLD_CHOICE_KEY,
-- the one of before, is never read.
M.MATERIAL_KEY = "hummer_aom_upg_boost_material"
M.SLOT_KEYS = { "hummer_aom_upg_pollution_slot1", "hummer_aom_upg_pollution_slot2", "hummer_aom_upg_pollution_slot3",
	"hummer_aom_upg_pollution_slot4" }
M.KEYS = { M.MATERIAL_KEY }
for _, k in ipairs(M.SLOT_KEYS) do M.KEYS[#M.KEYS + 1] = k end
-- the value of a key that keeps nothing (an upgrade not fitted, a slot not
-- asked yet): written, not left out, so a rebuild clears what was kept
M.NONE = ""

-- What params keep: { material = short name or nil, slots = { [k] = short
-- name } }; anything but a non-empty string is nothing kept
function M.kept(params)
	local out = { slots = {} }
	if type(params) ~= "table" then return out end
	local m = params[M.MATERIAL_KEY]
	if type(m) == "string" and m ~= M.NONE then out.material = m end
	for k, key in ipairs(M.SLOT_KEYS) do
		local v = params[key]
		if type(v) == "string" and v ~= M.NONE then out.slots[k] = v end
	end
	return out
end

-- The choices for an industry. info (all optional):
--   group      its group for pollution control's table (groups.lua)
--   listGroup  its group for the boost's lists (boost.groupOf)
--   stocks     its own stocks ({ cargoType } tables, vanilla's only)
--   kept       what params keep (M.kept), the ones to choose again left out
--   boost, pollution  the steps it is to have (0: none)
--   made       function(cargo resource name) -> true when some industry on
--              the map makes it; nil: not known (every candidate counts)
--   allowed    short name -> true, or a function: the only candidates a
--              fresh choice may take (nil: every one)
--   legacy     true: kept.slots is an older save's cargo (built by the
--              tables of before, not chosen by these rules): it does not
--              hold the boost's building material back. The boost comes
--              first, and a slot holding the material it takes is chosen
--              again (taken), as a slot holding a fixed cargo of the boost
--              is (a tropical saw mill's old chemicals, its material now)
--   workers    true: a raw industry's boost is built through workers and
--              food (raw_boost.builds): pollution control passes over its
--              foods, not the bridge's lists
-- Returns { material = short name or nil (only with the boost fitted and a
-- group asking one), slots = { [k] = short name } (the slots the step
-- asks, one asking nothing left out), list = the slots' in order, unmade =
-- { [short name] = true } of the fresh choices no industry was seen to
-- make }.
function M.resolve(info)
	info = type(info) == "table" and info or {}
	local kept = type(info.kept) == "table" and info.kept or {}
	local keptSlots = type(kept.slots) == "table" and kept.slots or {}
	local bStep = tonumber(info.boost) or 0
	local pStep = tonumber(info.pollution) or 0
	local made = type(info.made) == "function" and info.made or nil
	local out = { slots = {}, list = {}, unmade = {} }
	-- the slots the step asks keep their cargo; one of a slot not asked
	-- any more is nothing
	local chosen, held = {}, {}
	for k = 1, pollution.slots(pStep) do
		if type(keptSlots[k]) == "string" then
			chosen[k] = keptSlots[k]
			held[keptSlots[k]] = true
		end
	end
	local fitted = bStep > 0 and boost.usesMaterial(info.listGroup)
	local material
	if fitted then
		-- kept, else chosen, passing over what pollution control keeps
		local c, unmadeMat = boost.chooseMaterial(info.stocks, made, { kept = kept.material, exclude = not info.legacy and held or nil, allowed = info.allowed })
		material = c and pollution.short(c) or nil
		out.material = material
		if material and unmadeMat then out.unmade[material] = true end
	elseif boost.usesMaterial(info.listGroup) then
		-- the boost not fitted: its material as it would be chosen now, for
		-- pollution control to pass over (not kept: chosen when it is fitted)
		local c = boost.chooseMaterial(info.stocks, made, { allowed = info.allowed })
		material = c and pollution.short(c) or nil
	end
	local all = boost.allCargo(info.listGroup, info.stocks, material, info.workers)
	local list, unmade, bySlot = pollution.select(info.group, pStep, { stocks = info.stocks, exclude = all,
		-- what the fitted boost stocks is never stocked a second time
		taken = bStep > 0 and all or nil,
		made = made, allowed = info.allowed, chosen = chosen })
	out.list, out.slots = list, bySlot
	for k in pairs(unmade) do out.unmade[k] = true end
	return out
end

-- The choices as the construction script builds them (pollution.cargoFor,
-- boost.materialFor): what params keep, else chosen without the map from
-- the candidates of every climate, those every new map makes counted as
-- made (pollution.START_MADE: the game script's choice on a map of the
-- start; none of them free, the first free candidate). stocks: the industry's stocks now (its
-- own when ctx has none); ctx: { industry, stocks (its own), rules }
-- (recipe.context); steps: { boost, pollution }, the one being built (the
-- other kind's from params).
function M.build(params, stocks, ctx, steps)
	ctx = type(ctx) == "table" and ctx or {}
	steps = type(steps) == "table" and steps or {}
	local own = type(ctx.stocks) == "table" and ctx.stocks or stocks
	local listGroup = boost.groupOf(own, ctx)
	return M.resolve({
		group = pollution.groupOf(params, own, ctx),
		listGroup = listGroup,
		workers = rawBoost.builds(listGroup, params),
		stocks = own,
		kept = M.kept(params),
		boost = steps.boost or boost.step(params),
		pollution = steps.pollution or pollution.step(params),
		allowed = pollution.EVERY_CLIMATE,
		made = function(c) return pollution.START_MADE[pollution.short(c)] == true end,
	})
end

-- The params a rebuild carries for a resolve's result: every key, M.NONE
-- for nothing kept (an upgrade not fitted, a slot not asked)
-- (and, for a raw industry, res.rawMode under raw_boost.MODE_KEY: how
-- its boost is built, raw_boost.mode; nothing for any other industry;
-- and res.foods under raw_boost.FOODS_KEY: the foods the map shows)
function M.params(res)
	res = type(res) == "table" and res or {}
	local out = { [M.MATERIAL_KEY] = type(res.material) == "string" and res.material or M.NONE }
	local slots = type(res.slots) == "table" and res.slots or {}
	for k, key in ipairs(M.SLOT_KEYS) do out[key] = type(slots[k]) == "string" and slots[k] or M.NONE end
	if type(res.rawMode) == "string" then out[rawBoost.MODE_KEY] = res.rawMode end
	if type(res.foods) == "string" then out[rawBoost.FOODS_KEY] = res.foods end
	return out
end

-- "material bricks, slot 1 sand, slot 2 glass" for the log (only what is
-- chosen; "nothing" for none)
function M.describe(res)
	res = type(res) == "table" and res or {}
	local parts = {}
	if type(res.material) == "string" then parts[#parts + 1] = "material " .. res.material end
	for k = 1, #M.SLOT_KEYS do
		local v = type(res.slots) == "table" and res.slots[k] or nil
		if type(v) == "string" then parts[#parts + 1] = "slot " .. k .. " " .. v end
	end
	return #parts > 0 and table.concat(parts, ", ") or "nothing"
end

return M
