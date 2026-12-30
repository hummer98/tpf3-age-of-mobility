-- Vehicle pollution and noise by drive, year and size (D-20261115-51,
-- D-20261116-56, -58 and the decisions of 2026-11-16 relayed with them):
-- a loadModel modifier writes each vehicle model's metadata.emissions
-- idle / speed / power from a table made outside the mod
-- (an external builder: vehicle_values_model.lua on a vehicle inventory,
-- copied here as vehicle_emissions/model.lua and
-- table.lua). What the values say:
--   - electric << combustion (petrol and diesel as one) < steam;
--   - the same drive gets cleaner and quieter with the year, so per
--     passenger a newer vehicle beats an older one;
--   - road combustion vehicles' exhaust falls in steps at 1990, 2000 and
--     2010 in Europe, ten years earlier in North America and Japan
--     (D-20261116-64), diesel trains' later and less (2000, 2010),
--     electric vehicles' noise in steps at 1970, 1990, 2010, combustion
--     engines' noise a little at the same years;
--     era_and_region announces each step decade of the save's region
--     (texts.lua M.emission) while this feature is on;
--   - within an era and a drive, electric trams and combustion buses keep
--     vanilla's order of loud and quiet models: their noise is times their
--     vanilla noise score over the median of their kind and drive at their
--     year (model.lua MODEL_NOISE, D-20261129-09; at most x1 past the
--     medians' last decade), other mods' models by their own score, or for
--     -1 the score read back from base's values (1 without either);
--   - locomotives' power term follows their rated power (the engine
--     multiplies it by the share of power in use, not by kW);
--   - old freight wagons are as loud as a locomotive or a little louder;
--   - open bulk wagons and dump trucks raise dust, standing or running,
--     less from the 1990s and almost none from 2010 (model.lua M.DUST,
--     D-20261116-78; provisional, with its own multiplier "dust").
-- The shop (D-20261130-14): the score is written from the values too
-- (apply.lua scoreOf), so the shop's ratings and bars follow them, and its
-- detail table gives the value after the rating (vehicle_emissions/
-- shop.lua, shop.res.lua, shop.css.lua).
-- Overall size: the table's scale makes the road vehicles' mean at the
-- city point equal vanilla's; the setting multiplies on top (x1.0 = that).
--
-- Vehicles of other mods are not in the table. By default they get the
-- same rules from what their model says (carrier, year, engine type and
-- power, capacity, speed; vehicle_emissions/apply.lua rowFromMetadata):
-- left as vanilla made them, a mod's diesel bus of 2015 would emit like an
-- average vanilla bus, ten times our 2015 bus, and a mod's electric tram
-- would keep vanilla's pollution, so the steps and the drive order would
-- not hold for them. A model whose engines are of more than one type, or
-- that has no year, is left alone (which one runs in town is not in the
-- model). The setting "Other mods' vehicles" can leave them all alone
-- instead (for a mod that sets its own values on purpose).
--
-- The region: the steps differ by region and the values are written when
-- the models load, before any game script runs. So the region is decided
-- at load by era_and_region's own rule (region.atLoad: its setting, for
-- "auto" the map's name list from runFn's config dict, which the core hands
-- to modifiers as ctx.configDict) rather than read from its saved record.
-- Per-vehicle Modifiers at run time were not used: they replace a
-- vehicle's whole modifiers, and vehicle_aging sets them for its ageing
-- factors. The record can differ from the load-time decision only when the
-- region was changed in a running game or the name list mapping changed
-- after the save started (not cared for beyond a warning, D-20261116-40):
-- the game script then warns once per save; the values follow the
-- load-time region, the decade introductions the record.
local apply = require "hummer_age_of_mobility::/features/vehicle_emissions/apply.lua"
local check = require "hummer_age_of_mobility::/features/vehicle_emissions/region_check.lua"
local event = require "hummer_age_of_mobility::/features/vehicle_emissions/event.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"

local F = {}

F.id = "vehicle_emissions"
F.name = { ja = "車両の公害と騒音", en = "Vehicle pollution and noise" }
F.description = {
	ja = table.concat({
		"車両の公害と騒音を、駆動方式と登場した年で決めます。",
		"陸の車両の公害は蒸気がいちばん多く、電気はほとんど出しません。",
		"同じ駆動方式なら、新しい車両ほど、乗る人数あたりの公害と騒音が減ります。",
		"詳しくは、AoM ウィンドウの「公害と産業」タブで見られます。",
	}, "\n"),
	en = table.concat({
		"A vehicle's pollution and noise follow its drive and the year it came out.",
		"Among land vehicles, steam pollutes the most and electric hardly at all.",
		"Within a drive, newer vehicles make less pollution and noise per passenger.",
		"See the \"Pollution and industry\" tab of the AoM window for details.",
	}, "\n"),
}
F.defaultEnabled = true

F.params = {
	{
		key = "scale",
		name = { ja = "全体の倍率", en = "Overall multiplier" },
		tooltip = {
			ja = "すべての車両の公害と騒音に掛ける倍率。×1.0 で道路の車両（バス・トラック）の平均がバニラと同じ（欧州の段階で）。騒音の値は音の強さなので、2倍で +3 dB。",
			en = "Multiplier on every vehicle's pollution and noise. At x1.0 road vehicles (buses and trucks) average the same as vanilla (with Europe's steps). Noise values are sound intensity: twice is +3 dB.",
		},
		values = {
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 0.75, ja = "×0.75", en = "x0.75" },
			{ value = 1, ja = "×1.0", en = "x1.0" },
			{ value = 1.5, ja = "×1.5", en = "x1.5" },
		},
		default = 3,
	},
	{
		key = "other_mods",
		name = { ja = "ほかの MOD の車両", en = "Other mods' vehicles" },
		tooltip = {
			ja = "この MOD の表に無い車両（ほかの MOD の車両）。「同じ規則で計算」は駆動方式・年式・出力・定員（騒音は、その車両の騒音の点数も）から同じ規則で値を決める（方式が2つある車両と年式の無い車両はそのまま）。「そのまま」はその MOD の値を使う。",
			en = "Vehicles not in this mod's table (other mods' vehicles). \"Same rules\" sets their values from drive, year, power and capacity (for noise, also the vehicle's own noise score) by the same rules (vehicles with two drives or no year are left as they are). \"As they are\" keeps that mod's values.",
		},
		values = {
			{ value = true, ja = "同じ規則で計算", en = "Same rules" },
			{ value = false, ja = "そのまま", en = "As they are" },
		},
		default = 1,
	},
	{
		key = "dust",
		name = { ja = "バラ積みの粉じん", en = "Bulk load dust" },
		tooltip = {
			ja = table.concat({
				"バラ積みの貨車とダンプが、止まっていても出す粉じんの倍率です。",
				"×0 にすると出しません。",
				"1990年代に登場する車両から減り、2010年代以降の車両ではほぼ出ません。",
			}, "\n"),
			en = table.concat({
				"Multiplier on the dust that open bulk wagons and dump trucks give off,",
				"even when standing.",
				"At x0 they give off none.",
				"Vehicles introduced from the 1990s on give off less, from the 2010s on almost none.",
			}, "\n"),
		},
		values = {
			{ value = 0, ja = "×0（出さない）", en = "x0 (none)" },
			{ value = 0.5, ja = "×0.5", en = "x0.5" },
			{ value = 1, ja = "×1.0", en = "x1.0" },
			{ value = 2, ja = "×2.0", en = "x2.0" },
		},
		default = 3,
	},
}

-- one line per Lua state and kind of result (the loadModel modifier runs
-- in several states, each for many models)
local logged = setmetatable({}, { __mode = "k" })

local function once(ctx, key, msg)
	local seen = logged[ctx]
	if not seen then
		seen = {}
		logged[ctx] = seen
	end
	if seen[key] then return end
	seen[key] = true
	ctx.log.info(msg)
end

-- per ctx (one per install): the load-time region and where it came from
local regions = setmetatable({}, { __mode = "k" })

local function loadRegion(ctx)
	local r = regions[ctx]
	if r then return r[1], r[2] end
	local era = ctx.optionsOf and ctx.optionsOf("era_and_region") or nil
	local reg, source = region.atLoad(era, ctx.configDict)
	regions[ctx] = { reg, source }
	-- every game's dict has a climate: under "auto" a dict without one is a
	-- misread, and the values silently become Europe's
	local cd = type(ctx.configDict) == "table" and ctx.configDict or {}
	if not region.valid(era and era.region) and cd.nameList == nil and cd.climate == nil then
		ctx.log.warn("config dict unreadable at load (no nameList or climate): the vehicle values use " .. tostring(reg) ..
			"; set \"Era and region\" to the map's region to be sure")
	end
	return reg, source
end

-- per ctx: the vehicles that got bulk dust so far, by kind, and the first
-- of each kind; logged when the count reaches a power of two (the modifier
-- has no end of load to sum up at, and one line per model would flood the
-- log)
local dusted = setmetatable({}, { __mode = "k" })
-- the same count for this Lua state, for the closing line of postRunFn
-- (which gets a ctx of its own): there the true total, when this state
-- loaded the models before postRunFn
local stateDust = { n = 0, kinds = {}, light = 0 }

local function counts(t)
	local parts = {}
	for _, k in ipairs({ "rail_unpowered", "tram_unpowered", "truck" }) do parts[#parts + 1] = k .. " " .. tostring(t.kinds[k] or 0) end
	return string.format("%s; grain/cement %d", table.concat(parts, ", "), t.light)
end

local function logDust(ctx, fileName, d)
	stateDust.n = stateDust.n + 1
	stateDust.kinds[d.kind] = (stateDust.kinds[d.kind] or 0) + 1
	if d.weight ~= nil and d.weight < 1 then stateDust.light = stateDust.light + 1 end
	local t = dusted[ctx]
	if not t then
		t = { n = 0, kinds = {}, light = 0, first = {} }
		dusted[ctx] = t
	end
	t.n = t.n + 1
	t.kinds[d.kind] = (t.kinds[d.kind] or 0) + 1
	if d.weight ~= nil and d.weight < 1 then t.light = t.light + 1 end
	if not t.first[d.kind] then t.first[d.kind] = string.format("%s +%.3g (%s)", tostring(fileName), d.idle, tostring(d.why)) end
	local p = 1
	while p < t.n do p = p * 2 end
	if p ~= t.n then return end
	local ex = {}
	for _, k in ipairs({ "rail_unpowered", "tram_unpowered", "truck" }) do
		if t.first[k] then ex[#ex + 1] = t.first[k] end
	end
	ctx.log.info(string.format("bulk dust (x%s): %d so far (%s), first: %s", tostring(ctx.options.dust),
		t.n, counts(t), table.concat(ex, "; ")))
end

local function short(t)
	return string.format("idle %.3g speed %.3g power %.3g", t.idle, t.speed, t.power)
end

F.modifiers = {
	loadModel = function(fileName, data, ctx)
		local md = type(data) == "table" and data.metadata or nil
		if type(md) ~= "table" or type(md.transportVehicle) ~= "table" then return data end
		local before = nil
		if type(md.emissions) == "table" and type(md.emissions.pollution) == "table" then before = md.emissions.pollution.idle end
		local reg, source = loadRegion(ctx)
		local v, why = apply.patch(fileName, data, ctx.options.scale, ctx.options.other_mods, reg, ctx.options.dust)
		if v and v.dust then logDust(ctx, fileName, v.dust) end
		if v then
			once(ctx, v.source, string.format("%s values (x%s, %s from %s), first: %s %s: pollution %s (vanilla idle %s), noise %s",
				v.source, tostring(ctx.options.scale), tostring(reg), tostring(source), tostring(fileName), tostring(v.class), short(v.pollution),
				tostring(before), short(v.noise)))
		else
			once(ctx, "skip " .. tostring(why), "left as it is (" .. tostring(why) .. "), first: " .. tostring(fileName))
		end
		return data
	end,
}

-- the total of this Lua state's bulk dust at the end of the load (one line)
F.postRunFn = function(ctx)
	ctx.log.info(string.format("bulk dust total at postRunFn (x%s): %d (%s)%s", tostring(ctx.options.dust), stateDust.n,
		counts(stateDust), stateDust.n == 0 and " - none in this Lua state so far (x0, or the models load in another state)" or ""))
end

-- per worker: updates since this worker last looked (a cache, not state)
local sinceCheck

F.gameScript = {
	stateVersion = 1,
	-- warned: the "setting>recorded" pair last warned about; year: the game
	-- year last seen, for the PCC window of 1945 (event.lua)
	init = function(_ctx) return {} end,
	update = function(ctx, _dt)
		event.look(ctx)
		sinceCheck = (sinceCheck or check.EVERY) + 1
		if sinceCheck < check.EVERY then return end
		sinceCheck = 0
		check.run(ctx)
	end,
}

return F
