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
	ja = "車両の公害・騒音を駆動方式と年式で決め直す。陸の車両では、電気はほぼ公害なし、内燃機関（ガソリン・ディーゼル）、蒸気の順に汚い。同じ方式なら新しい車両ほど同じ人数あたりきれいで静か。道路の内燃機関の車両は1990・2000・2010年代（北米・日本は10年早い。文化圏は「時代と文化圏」の設定）に排ガスが段階的に減り、ディーゼル列車は遅れて少しだけ減る。道路・トラム・鉄道の電気と内燃機関の車両は、1970・1990・2010年代に静かになる。電気のトラムと内燃機関のバスは、同じ時代の型の中でも、バニラで騒音の大きい型ほどうるさく、小さい型ほど静かになる（0.67〜1.5倍）。バラ積みの貨車（鉄道・トラム）とダンプは、止まっていても粉じん（公害）を出す。1990年代から減り、2010年代以降はほぼ出ない（穀物・セメント専用の貨車（ほかの MOD など）は軽め、汎用・有蓋・液体・長物の貨車は出さない）。全体の大きさは、道路の車両の平均がバニラと同じになるよう合わせてある（欧州の段階で）。",
	en = "Vehicles' pollution and noise follow their drive and year. Among land vehicles, electric is nearly clean, then combustion (petrol and diesel), then steam. Within a drive, newer vehicles are cleaner and quieter per passenger. Road combustion vehicles' exhaust falls in steps in the 1990s, 2000s and 2010s (ten years earlier in North America and Japan; the cultural region is \"Era and cultural region\"'s cultural region); diesel trains' later and less. Electric and combustion vehicles on road, tram and rail get quieter in the 1970s, 1990s and 2010s. Electric trams and combustion buses also differ by model within an era: models vanilla rates louder than others of their time are louder, quieter ones are quieter (x0.67 to x1.5). Open bulk wagons (rail and tram) and dump trucks raise dust even when standing; less from the 1990s, almost none from the 2010s (wagons made for grain or cement only, as in other mods, less; universal, box, tank and flatbed wagons none). Overall, road vehicles average the same as vanilla (with Europe's steps).",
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
			ja = "バラ積みの貨車（鉄道・トラム）とダンプが、止まっていても出す公害（粉じん）の倍率。×1.0 で1両あたりトラック1台の巡航の約1/8（1989年までの車両。1990年代 6割、2000年代 3割、2010年以降ほぼ 0）。×0 で出さない。全体の倍率も掛かる。ほかの MOD の貨車も同じ判定（設定「ほかの MOD の車両」が「そのまま」なら付かない）。",
			en = "Multiplier on the pollution (dust) that open bulk wagons (rail and tram) and dump trucks give off, standing or running. At x1.0 a wagon gives about 1/8 of a truck at cruise (vehicles up to 1989; 60% in the 1990s, 30% in the 2000s, almost none from 2010). x0: none. The overall multiplier applies too. Other mods' wagons by the same rule (none when \"Other mods' vehicles\" is \"As they are\").",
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
