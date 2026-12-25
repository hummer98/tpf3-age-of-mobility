-- Vehicle lifespans by kind (decision 2026-11-16: rail should last
-- longer, realistically too; rail is a little hard done by in this game,
-- trams and light rail being unusually strong). Vanilla gives buses 15,
-- trucks 7.5-20, trams 12.5-25, locomotives 12.5-27.5, multiple units
-- 17.5-25, coaches 15-25, wagons 22.5-25, ships 25 and planes 15-29 years
-- (306 vanilla models, 2026-11-16): rail lives no longer than a tram.
-- Here each carrier gets a lifespan of at least its realistic guide
-- (vehicle_lifespans/model.lua M.YEARS): road 15, rail 35 (a setting),
-- water 30, air 25 years. Powered trams keep vanilla's (a decision:
-- they are strong enough already). Unpowered rail and tram models
-- (coaches, wagons, trailer cars) get the rail years as the locomotives
-- do (D-20261206-15, model.lua M.UNPOWERED_AS_RAIL). A model with a
-- longer one keeps it (never shortened), one without a lifespan stays
-- without.
--
-- A feature of its own, not part of vehicle_aging: it is a load-time
-- change of the models (loadModel), active from the next load, and it also
-- changes what vanilla shows and does with the lifespan (the store's and
-- the vehicle window's lifespan, the line window's age), with or without
-- the ageing. vehicle_aging reads the lifespans from the models, so the two
-- agree by themselves. Vehicles already bought get the new lifespan too
-- (it is the model's, the purchase time stays).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local number = require "hummer_age_of_mobility::/core/number.lua"
local model = require "hummer_age_of_mobility::/features/vehicle_lifespans/model.lua"
-- the vehicle window's read and tick are vehicle_aging's (its plugin shows
-- this feature's rail line only with vehicle_aging off: on, its bar has
-- the lifespan, D-20261216-01)
local aging = require "hummer_age_of_mobility::/features/vehicle_aging/model.lua"

local F = {}

F.id = "vehicle_lifespans"
F.name = { ja = "車両の耐用年数（鉄道は長持ち）", en = "Vehicle lifespans (rail lasts longer)" }
F.description = {
	ja = "車両の耐用年数を種類ごとの現実の目安にそろえます。バス・トラック15年、鉄道（機関車・電車・気動車・客車・貨車）35年（設定）、船30年、飛行機25年。トラムの動力車はバニラの値を使い、トラムの動力のない車両は鉄道と同じ年数です。バニラの値の方が長い車両はそのままで、短くはしません。バニラの表示する耐用年数と、車両の経年劣化が始まる時期に効きます。",
	en = "Sets vehicle lifespans to a realistic guide per kind: buses and trucks 15 years, rail (locomotives, multiple units, coaches and wagons) 35 (a setting), ships 30, planes 25. Powered trams keep their vanilla lifespans; unpowered tram cars take the rail lifespan. A vehicle with a longer vanilla lifespan keeps it; none is shortened. Applies to the lifespan vanilla shows and to when vehicle ageing starts.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "rail_years",
		name = { ja = "鉄道車両の耐用年数", en = "Rail vehicle lifespan" },
		tooltip = {
			ja = "機関車・電車・気動車・客車・貨車と、トラムの動力のない車両の耐用年数（これより長いバニラの値はそのまま）。",
			en = "Lifespan of locomotives, multiple units, coaches and wagons, and of unpowered tram cars (a longer vanilla value is kept).",
		},
		values = {
			{ value = 30, ja = "30年", en = "30 years" },
			{ value = 35, ja = "35年", en = "35 years" },
			{ value = 40, ja = "40年", en = "40 years" },
		},
		default = 2,
	},
	{
		key = "other_mods",
		name = { ja = "ほかの MOD の車両", en = "Other mods' vehicles" },
		tooltip = {
			ja = "ほかの MOD が追加した車両にも同じ規則を当てるか（種類が読める車両だけ）。",
			en = "Whether vehicles added by other mods follow the same rule (those whose kind can be read).",
		},
		values = {
			{ value = "all", ja = "当てる", en = "Apply" },
			{ value = "vanilla", ja = "バニラの車両だけ", en = "Vanilla vehicles only" },
		},
		default = 1,
	},
}

-- {1}: the vehicle's lifespan in years (the shortest of its parts')
F.strings = {
	vehicle_rail = {
		ja = "鉄道の車両は長持ちします（耐用年数 {1}年）",
		en = "Rail vehicles last long (lifespan {1} years)",
	},
}

-- one line per install for the first lengthened model, one per carrier
-- for its first; keyed by ctx (one per install), weak
local logged = setmetatable({}, { __mode = "k" })

F.modifiers = {
	loadModel = function(fileName, data, ctx)
		if not model.carrierOf(data) or model.isPlaceholder(fileName) then return data end
		if ctx.options.other_mods == "vanilla" and not model.isVanilla(fileName) then return data end
		local new, old, c = model.target(data, model.years(ctx.options.rail_years), fileName)
		if not new then return data end
		data.metadata.maintenance.lifespan = new
		local seen = logged[ctx]
		if not seen then
			seen = {}
			logged[ctx] = seen
		end
		if not seen[c] then
			seen[c] = true
			ctx.log.info(string.format("%s lifespan %.1f -> %.1f years (first: %s)", c,
				old / model.YEAR_SECONDS, new / model.YEAR_SECONDS, tostring(fileName)))
		end
		return data
	end,
}

------------------------------------------------------------------------
-- GUI: the vehicle window's rail line
------------------------------------------------------------------------

local function field(t, k)
	if t == nil then return nil end
	local ok, v = pcall(function() return t[k] end)
	return ok and v or nil
end

-- the shortest lifespan (s) of a vehicle's parts, nil when none is known
local function shortestLifespan(tv)
	local list = engine.vec(field(field(tv, "transportVehicleConfig"), "vehicles"))
	local life
	for i = 1, engine.maxn(list) do
		local id = field(field(list[i], "part"), "modelId")
		local ok, v = pcall(function() return api.res.modelRep.get(id).metadata.maintenance.lifespan end)
		v = ok and tonumber(v) or nil
		if v and v > 0 and (life == nil or v < life) then life = v end
	end
	return life
end

-- { rail = line } for a rail vehicle whose lifespan this feature set (at
-- least the setting: not a mod's vehicle left alone, nor one whose
-- model was loaded with the feature off), nil otherwise. Main thread only (fireGuiScriptEvent).
local function railLine(ctx, entity, lang)
	local v = tonumber(entity)
	if not v or not engine.exists(v) then return nil end
	local tv = engine.getComp(v, api.type.ComponentType.TRANSPORT_VEHICLE)
	if not tv then return nil end
	local E = field(field(api.type, "enum"), "Carrier")
	if E == nil or field(tv, "carrier") ~= field(E, "RAIL") then return nil end
	local life = shortestLifespan(tv)
	local want = tonumber(ctx.options.rail_years)
	if not life or not want or life + 1 < want * model.YEAR_SECONDS then return nil end
	local y = life / model.YEAR_SECONDS
	lang = lang or text.language()
	local s = text.get(F.id, "vehicle_rail", F.strings.vehicle_rail, lang)
	return { rail = (s:gsub("{1}", number.short(y, 1, lang))) }
end

-- per GUI Lua state, only to skip work: by the clock, by frames without one
local TICK_SECONDS, TICK_FRAMES = 2, 120
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES)

F.gameScript = {
	-- the read reaches guiHandleEvent only when subscribed here
	events = { aging.EV_READ },
	handleEvent = function() return nil end,
}

F.gui = {
	-- the window's tick while vehicle_aging is off (on, it fires its own)
	update = function(ctx)
		if ctx.isOn("vehicle_aging") == true then return end
		if not tick() then return end
		if api and api.gui and api.gui.fireReactEvent then pcall(api.gui.fireReactEvent, aging.EV_TICK, {}) end
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if name ~= aging.EV_READ then return nil end
		return railLine(ctx, type(param) == "table" and param.entity or nil)
	end,
}

return F
