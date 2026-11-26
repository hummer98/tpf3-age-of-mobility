-- Express fares (decisions D-20261115-62, D-20261116-61, D-20261116-63):
-- a line fast enough against the era's private car is rated "express" or
-- "limited express", and every passenger of it pays more. Vanilla prices a
-- ride by its distance, so a faster railway (dearer vehicles and track)
-- earned no more and only cost more (the need to speed up railways ended
-- up hurting profitability, 2026-11-15). The rating is by
-- line, from how the line runs (the player can see it and aim for it),
-- not by passenger; that is kept open to rethinking (D-20261115-62).
--
-- Every month, per line: scheduled speed = the straight-line length of a
-- lap (stop to stop, back to the first) / the lap time with stops, the
-- median over the line's vehicles, smoothed with the month before
-- (express_fare/model.lua). Against the era's car speed x a factor (the
-- setting): at 0.8 of it "express" +15%, at 1.0 "limited express" +30%
-- to +60% by the era's car (model.LIMITED_RATES), and from 1981 a railway
-- line (no light rail) at model.SUPER_KMH (150 km/h) a "super" express +100%
-- (D-20261121-01; the super tier's 150 km/h set by D-20261123-17). A railway line with a light rail
-- vehicle is rated only where trams are. The month's ratings go to the state
-- (express = { [line] = multiplier }); the fare event answers [i] for each
-- ride on such a line, which the core multiplies with the other features'
-- answers (minimum-distance fare, price index; core/dispatch.lua combine).
--
-- Measuring version: a month line with the counts and, for the lines
-- nearest their threshold, the straight-line and route-length figures,
-- the lap with stops, the sum of sectionTimes and the vehicles, so a test
-- game can settle the factor and what sectionTimes holds
-- (docs/express_fare_ingame.md).
--
-- The line window gets a card (express_fare/line.res.lua): the tier, the
-- speed, the thresholds and how far off the next tier is, and while the
-- window is open the estimate as the line runs now (the month's measure
-- read on the spot, D-20261118-03); the vehicle window the rating of the
-- vehicle's line (express_fare/vehicle_eow.res.lua); the era
-- introduction names the new threshold in the decades it changes
-- (era_and_region/texts.lua expressLines).
local engine = require "hummer_age_of_mobility::/core/engine.lua"
local clock = require "hummer_age_of_mobility::/core/clock.lua"
local text = require "hummer_age_of_mobility::/core/text.lua"
local region = require "hummer_age_of_mobility::/features/era_and_region/region.lua"
local model = require "hummer_age_of_mobility::/features/express_fare/model.lua"
local perf = require "hummer_age_of_mobility::/core/perf.lua"

local F = {}

F.id = "express_fare"
F.name = { ja = "特急料金（速い路線の割増）", en = "Express fares" }
F.description = {
	ja = "路線ごとに毎月、停車込みの平均速度（停留所間の直線距離の合計 ÷ 停車を含む1周の時間。鉄道でいう表定速度）を測り、基準（その時代の自家用車の速さ × 係数。自家用車がまだ遅い時代は下限の特急 50 km/h・急行 40 km/h）と比べます。基準の0.8倍以上の路線は「急行」で運賃 +15%、基準以上は「特急」で +30%〜+60%（自家用車が速い時代ほど高い）、1981年からは 150 km/h 以上の鉄道の路線が「超特急」で +100%。割増は乗客全員の運賃に、最低距離運賃と物価指数の上から掛かります。初期設定（鉄道だけ）では、ライトレールが含まれる路線は対象外です。超特急は、どの設定でもライトレールを除く鉄道の路線だけです。路線ウィンドウに停車込みの平均速度・基準・あと何 km/h・割増率と、今の運行での見込みが出ます。車両ウィンドウにも、その車両の路線の認定が出ます。基準と率は時代紹介でも知らせます。",
	en = "Measures each line's average speed with stops every month (the straight-line length between its stops over a lap with stops) and compares it with a threshold (the era's car speed x a factor; while cars are still slow, a floor of limited express 50 km/h, express 40 km/h). Lines at 0.8 of the threshold are expresses (fares +15%), at the threshold limited expresses (+30% to +60%, the faster the era's cars the higher), and from 1981 railway lines at 150 km/h or more super expresses (+100%), for every passenger, on top of the minimum-distance fare and the price index. Under the default (railways only), lines with light rail vehicles are not rated; the super express is for railway lines without light rail whatever the setting. The line window shows the speed, the thresholds, how far off the next tier is, the surcharge and the estimate as the line runs now, and the vehicle window shows its line's rating; the era introductions announce the thresholds and rates.",
}
F.defaultEnabled = true

F.params = {
	{
		key = "coef",
		name = { ja = "基準の係数（自家用車の速さに掛ける）", en = "Threshold factor (times the car's speed)" },
		tooltip = {
			ja = "特急の基準 = その時代の自家用車の速さ × この係数。急行はその0.8倍。ただし自家用車がまだ遅い時代は、下限の特急 50 km/h・急行 40 km/h を使います（係数は下限には掛かりません）。超特急の 150 km/h と特急の率も、係数では変わりません。停車込みの平均速度は停留所間の直線で測るので、線路の曲がり（直線の約1.2〜1.3倍）のぶん列車に厳しくならないよう、初期設定の係数は 0.8（= 1/1.25）にしています。変更は次の月の判定から有効になります。",
			en = "Limited express threshold = the era's car speed x this factor; express is 0.8 of that. While cars are still slow, the floor of limited express 50 km/h, express 40 km/h applies instead (the factor does not scale the floor). Nor does it change the super express's 150 km/h or the limited express's rate. The speed is measured on the straight line between stops, and tracks run about 1.2-1.3 times that, so the default factor, 0.8 (= 1/1.25), keeps trains from being judged slower for their curves. A change counts from the next month's rating.",
		},
		values = {
			{ value = 0.6, ja = "0.6", en = "0.6" },
			{ value = 0.7, ja = "0.7", en = "0.7" },
			{ value = 0.8, ja = "0.8", en = "0.8" },
			{ value = 0.9, ja = "0.9", en = "0.9" },
			{ value = 1.0, ja = "1.0", en = "1.0" },
		},
		default = 3,
	},
	{
		key = "modes",
		name = { ja = "対象の路線", en = "Lines rated" },
		tooltip = {
			ja = "割増の対象にする路線の種類。基準が自家用車なので、初期設定は鉄道（地下鉄を含み、ライトレールを除く）だけです。ライトレールが1両でも含まれる路線は、鉄道だけの設定では対象外です。飛行機はいつも自家用車より速く、同じ道路を走るバスはほとんど追い越せません。超特急は、どの設定でもライトレールを除く鉄道の路線だけです。",
			en = "Which kinds of line can earn the surcharge. The threshold is the car, so by default railways only (metro included, light rail not): a line with even one light rail vehicle is not rated under railways only. Planes are always faster than cars, and buses on the same roads can hardly overtake them. The super express is for railway lines without light rail only, whatever this is set to.",
		},
		values = {
			{ value = "rail", ja = "鉄道だけ", en = "Railways only" },
			{ value = "land", ja = "鉄道・トラム・バス", en = "Rail, tram and bus" },
			{ value = "all", ja = "すべて（船・飛行機も）", en = "All (ships and planes too)" },
		},
		default = 1,
	},
}

-- the era introduction's threshold line, for the translation files (model.lua)
F.runtimeStrings = model.runtimeStrings()
F.strings = {
	line_title = { ja = "特急料金", en = "Express fare" },
	-- the tier beside the speed, the fare's effect under preference_price
	line_tier_limited = { ja = "特急", en = "Limited express" },
	line_tier_express = { ja = "急行", en = "Express" },
	-- the third tier (D-20261121-01; aom-text's wording)
	line_tier_super = { ja = "超特急", en = "Super express" },
	line_tier_none = { ja = "割増なし", en = "No surcharge" },
	line_speed_value = { ja = "{1} km/h", en = "{1} km/h" },
	line_fare_tip = { ja = "乗客の運賃の割増", en = "Surcharge on passenger fares" },
	line_freight = { ja = "割増は旅客だけです。この路線は旅客を運ばないので収入は変わりません。", en = "Only passengers pay the surcharge; this line carries no passengers, so its income does not change." },
	line_speed = { ja = "停車込みの平均速度: {1} km/h（毎月測って前の月と均した値。認定はこちら）・今月の測定 {2} km/h", en = "Average speed with stops: {1} km/h (measured monthly, smoothed with the month before; rated on this), this month's measurement {2} km/h" },
	line_speed_noraw = { ja = "停車込みの平均速度: {1} km/h（毎月測って前の月と均した値。認定はこちら）・今月は測れませんでした（前の値のまま）", en = "Average speed with stops: {1} km/h (measured monthly, smoothed with the month before; rated on this), not measured this month (the last value kept)" },
	line_speed_how = { ja = "停車込みの平均速度 = 停留所間の直線距離の合計 ÷ 停車を含む1周の時間（鉄道でいう表定速度）。最高速度や今の速度とは別です。速くしてから認定に届くまで1〜2か月かかります。", en = "Average speed with stops = the straight-line length between the stops over a lap with stops (what railways call the scheduled speed). It is not the top speed or the current speed. After a line is sped up, the rating follows within a month or two." },
	line_not_measured = { ja = "停車込みの平均速度: まだ測れていません（毎月はじめに、1周以上走った車両で測ります）", en = "Average speed with stops: not measured yet (measured at the start of each month, on vehicles that ran a full lap)" },
	-- the values only: how they are made is line_basis's, under them
	line_threshold = { ja = "基準: 特急 {1} km/h・急行 {2} km/h", en = "Thresholds: limited express {1} km/h, express {2} km/h" },
	-- while the floor holds (model.LIMITED_FLOOR_KMH): only the mark; the
	-- era's car x factor with today's numbers read as "about to pass it",
	-- so how the floor works is in line_basis
	line_threshold_floor = { ja = "基準: 特急 {1} km/h・急行 {2} km/h（下限）", en = "Thresholds: limited express {1} km/h, express {2} km/h (floor)" },
	-- a line the super tier is open for: {1} super, {2} limited, {3}
	-- express, the super first (the UI design's proposal 3.; aom-text's
	-- draft)
	line_threshold_super = { ja = "基準: 超特急 {1} km/h・特急 {2} km/h・急行 {3} km/h", en = "Thresholds: super express {1} km/h, limited express {2} km/h, express {3} km/h" },
	-- how the thresholds are made, beside them in the tooltip ({1}/{2}: the
	-- floor; {3}/{4}: the super tier's km/h and year, given though unused)
	line_basis = { ja = "基準は、その時代の自家用車の速さ × 係数です。自家用車がまだ遅い時代は、下限の特急 {1} km/h・急行 {2} km/h になります。", en = "The thresholds are the era's car speed x a factor; while cars are still slow, a floor of limited express {1} km/h, express {2} km/h holds." },
	-- line_basis on a line the super tier is open for, the same {1}-{4}:
	-- the super tier's km/h is not the car x factor (aom-text's draft)
	line_basis_super = { ja = "基準は、その時代の自家用車の速さ × 係数です。自家用車がまだ遅い時代は、下限の特急 {1} km/h・急行 {2} km/h になります。{4}年からの超特急は {3} km/h で、時代や文化圏、係数では変わりません。", en = "The thresholds are the era's car speed x a factor; while cars are still slow, a floor of limited express {1} km/h, express {2} km/h holds. The super express, from {4}, is {3} km/h whatever the era, the cultural region or the factor." },
	line_above = { ja = "特急の基準を {1} km/h 上回っています", en = "{1} km/h above the limited express threshold" },
	line_to_limited = { ja = "特急まで あと {1} km/h", en = "{1} km/h more for a limited express" },
	line_to_express = { ja = "急行まで あと {1} km/h（特急まで {2} km/h）", en = "{1} km/h more for an express ({2} km/h for a limited express)" },
	line_at = { ja = "特急の基準ちょうどです", en = "Right at the limited express threshold" },
	-- the super tier's notes, once it is open for the line (aom-text's
	-- draft): to_super replaces line_above / line_at on a limited express
	line_to_super = { ja = "超特急まで あと {1} km/h", en = "{1} km/h more for a super express" },
	line_above_super = { ja = "超特急の基準を {1} km/h 上回っています", en = "{1} km/h above the super express threshold" },
	line_at_super = { ja = "超特急の基準ちょうどです", en = "Right at the super express threshold" },
	line_how = { ja = "割増は乗客全員の運賃に掛かります（貨物の運賃には掛かりません）。止めた車両・車庫の車両は数えません。", en = "The surcharge applies to every passenger's fare (not to freight). Stopped vehicles and vehicles in a depot are not counted." },
	-- beside the speed's number, in grey (the design's 3c): what it is
	line_speed_name = { ja = "停車込みの平均速度", en = "average speed with stops" },
	-- the line window's estimate (D-20261118-03): the clock row under the
	-- card's line, its tier in brackets, the grey note under it
	line_est_label = { ja = "今の運行での見込み", en = "Expected as it runs now" },
	line_est_limited = { ja = "（特急の基準に届く見込み）", en = "(on course for a limited express)" },
	line_est_express = { ja = "（急行の基準に届く見込み）", en = "(on course for an express)" },
	line_est_super = { ja = "（超特急の基準に届く見込み）", en = "(on course for a super express)" },
	line_est_none = { ja = "（まだどの基準にも届かない見込み）", en = "(not on course for any yet)" },
	line_est_note = { ja = "見込みは、走っている車両の直近の1周の中央値です（止めた車両・車庫の車両は数えません）。認定は月ごとに測って前の月と均すので、見込みとずれることがあります。", en = "The estimate is the median of the last laps of the vehicles in service (stopped vehicles and those in a depot are not counted). The rating is measured monthly and smoothed with the month before, so it can differ from the estimate." },
	-- no train has run a full lap yet: the lap from the line's frequency
	line_est_note_frequency = { ja = "1周した車両がまだ無いので、運行間隔から出した見込みです。", en = "No vehicle has run a full lap yet, so this estimate comes from the line's interval." },
	-- a line not rated yet (not measured): under the estimate instead of
	-- line_est_note, which would read as why the two differ
	line_est_note_unrated = { ja = "認定は、次の月のはじめに初めて決まります。", en = "The first rating comes at the start of next month." },
	-- the vehicle window's card: its line's rating (the line's name a link)
	vehicle_line = { ja = "路線 {1} の認定（路線ウィンドウと同じ）", en = "Rating of line {1} (as in the line window)" },
	vehicle_line_tip = { ja = "路線ウィンドウを開きます", en = "Opens the line's window" },
	vehicle_no_line = { ja = "路線に入っていないので、特急料金はありません。", en = "Not on a line, so no express fare." },
	line_not_eligible = { ja = "この種類の路線は特急料金の対象外です（設定の「対象の路線」）。", en = "Lines of this kind are not rated for express fares (setting \"Lines rated\")." },
	-- a railway line with light rail while trams are not rated
	-- (D-20261121-01; the English aom-text's draft)
	line_not_eligible_lightrail = { ja = "ライトレールが含まれる路線は特急料金の対象外です。", en = "Lines with light rail vehicles are not rated for express fares." },
}

local FARE = "OnCalcTicketPrice"
local PASSENGERS = "SimEntityAtVehicleSystem"
-- line window -> GUI script (fireGuiScriptEvent): the card's data; the
-- game script must subscribe to it for it to reach guiHandleEvent
-- (the names live in the model: the line window's script reads them too)
local EV_READ = model.EV_READ
-- GUI script -> line window (fireReactEvent): read again
local EV_TICK = model.EV_TICK
-- vehicle window -> GUI script: the vehicle's card
local EV_VEHICLE = model.EV_VEHICLE

-- the measuring log: the lines shown in detail, at most this many, and
-- only those at least this far up to their limited express threshold
local LOG_LINES = 5
local LOG_MIN_RATIO = 0.5
-- the lines whose route length is read (a vehicle's MOVE_PATH), and the
-- edges read at most per line
local ROUTE_LINES = 5
local ROUTE_MAX_EDGES = 3000
-- vehicles of a line whose path is read at most (a path not of a whole
-- section moves on to the next one)
local ROUTE_VEHICLES = 3
-- a month's measuring taking longer than this (s, os.time) logs a line
local SLOW_SECONDS = 1
-- seconds between two GUI ticks; frames between two where the time
-- cannot be read
local TICK_SECONDS = 2
local TICK_FRAMES = 120
-- seconds a line's estimate is kept (the line window reads every tick;
-- the estimate reads every vehicle and stop of the line), and the lines
-- kept at most (one per open line window)
local EST_SECONDS = 5
local EST_LINES = 8
-- an estimate taking longer than this (ms, core/perf.lua's clock) logs a line
local EST_SLOW_MS = 20

------------------------------------------------------------------------
-- engine reads
------------------------------------------------------------------------

local function field(o, k)
	if o == nil then return nil end
	local ok, v = pcall(function() return o[k] end)
	return ok and v or nil
end

local function CT() return api.type.ComponentType end

local function monthOf(now)
	local ok, y = pcall(api.util.getDefaultYearDuration)
	y = ok and tonumber(y) or nil
	if not now or not y or y <= 0 then return nil end
	return math.floor(now / (y / 12))
end

local function year()
	local ok, y = pcall(function() return api.engine.util.getYear() end)
	return ok and tonumber(y) or nil
end

-- the middle of an entity's bounding box (base entity_util.getPosition)
local function posOf(e)
	if e == nil then return nil end
	local bv = engine.getComp(e, CT().BOUNDING_VOLUME)
	local bb = field(bv, "bbox")
	local lo, hi = field(bb, "min"), field(bb, "max")
	local x0, y0, x1, y1 = tonumber(field(lo, "x")), tonumber(field(lo, "y")), tonumber(field(hi, "x")), tonumber(field(hi, "y"))
	if not (x0 and y0 and x1 and y1) then return nil end
	return { x = (x0 + x1) / 2, y = (y0 + y1) / 2 }
end

-- a line stop's place: its station (within the station group), else the
-- group's own box
local function stopPos(stop)
	local group = field(stop, "stationGroup")
	local sg = engine.getComp(group, CT().STATION_GROUP)
	local stations = engine.vec(field(sg, "stations"))
	local st = stations[(tonumber(field(stop, "station")) or 0) + 1]
	return posOf(st) or posOf(group)
end

local function enumValue(kind, name)
	local ok, v = pcall(function() return api.type.enum[kind][name] end)
	return ok and v or nil
end

-- the api.type.enum.Carrier name of a value, nil when unknown
local function carrierName(v)
	if v == nil then return nil end
	for _, n in ipairs({ "RAIL", "ROAD", "TRAM", "WATER", "AIR", "OTHER" }) do
		local e = enumValue("Carrier", n)
		if e ~= nil and e == v then return n end
	end
	return nil
end

-- The transport modes a light rail vehicle has besides the railway's
-- (vanilla's line_util.hasLightrailRail: a RAIL vehicle with any of TRAM,
-- ELECTRIC_TRAM, TRAM_TRACK, ELECTRIC_TRAM_TRACK is light rail, bought at
-- a railway depot and run on rail track)
-- Whether a RAIL vehicle is light rail: true / false, nil when its modes
-- cannot be read. Read as vanilla's GUI reads them (vehicle_store_util
-- getTransportModeMapForVehicles, entity_window_hud): the component's
-- config.transportModes indexed by the api.type.enum.TransportMode value
-- itself (not + 1, unlike config.capacities), true for a mode it has
-- (a 1 taken as true too). Whether the game script reads the same as the
-- GUI is not known yet: nil is then counted (the month's log) and the
-- caller takes the vehicle as a railway's, as before light rail was told
-- apart, so an unreadable field never takes every railway (metro
-- included) off the fares. A shape other than the GUI's (a list from 1,
-- as config.capacities) would not raise but read the neighbouring modes:
-- so a vehicle with none of the train or tram modes read as had is taken
-- as unreadable too (every RAIL vehicle has one of them), not as a railway
-- told apart.
local HAS_MODES = { "TRAIN", "ELECTRIC_TRAIN", "TRAM", "ELECTRIC_TRAM", "TRAM_TRACK", "ELECTRIC_TRAM_TRACK" }
local TRAM_MODE = { TRAM = true, ELECTRIC_TRAM = true, TRAM_TRACK = true, ELECTRIC_TRAM_TRACK = true }
local function isLightrail(tv)
	local modes = field(field(tv, "config"), "transportModes")
	if modes == nil then return nil end
	local any, tram = false, false
	for _, n in ipairs(HAS_MODES) do
		local e = enumValue("TransportMode", n)
		if e ~= nil then
			local ok, v = pcall(function() return modes[e] end)
			if ok and (v == true or (tonumber(v) or 0) > 0) then
				any = true
				if TRAM_MODE[n] then tram = true end
			end
		end
	end
	if not any then return nil end
	return tram
end

-- whether a vehicle can carry passengers now: true / false, nil when it
-- cannot be told (vanilla's vehicle_util.isCurrentlyAbleToHoldPassengers:
-- config.capacities[passenger cargo type + 1] > 0)
local function carriesPassengers(tv)
	local ok, v = pcall(function()
		local id = api.res.cargoTypeRep.getPassengerCargoTypeId()
		return tonumber(tv.config.capacities[id + 1])
	end)
	if not ok or v == nil then return nil end
	return v > 0
end

-- why a vehicle is not counted before its departures are read, nil when
-- it is to be read
local function skipVehicle(tv)
	if tv == nil then return "gone" end
	if field(tv, "userStopped") == true then return "stopped" end
	local st = field(tv, "state")
	if st ~= nil and (st == enumValue("TransportVehicleState", "IN_DEPOT") or st == enumValue("TransportVehicleState", "GOING_TO_DEPOT")) then
		return "depot"
	end
	-- the depot field is not read: whether it keeps the depot a vehicle
	-- left from is not known, and if so every vehicle would count as in one
	if field(tv, "noPath") == true then return "noPath" end
	return nil
end

-- One line this month: { key, name, n (stops), points, straight (m),
-- carrier, vehicles (ids), total, used, laps, sums, speed (km/h or nil),
-- lap, sum (medians), lightrail (light rail vehicles), modesUnread
-- (vehicles whose modes could not be read), rail (a railway line: the
-- super tier's) }; why counts the vehicles not used by reason into
-- excluded. nil when the line cannot be read.
-- modes: the carrier names rated (model.MODES); a line of another kind
-- comes back with other = true (other = "lightrail": a railway line with
-- light rail while trams are not rated, D-20261121-01), its vehicles not
-- read further.
local function sampleLine(line, now, excluded, modes)
	local lc = engine.getComp(line, CT().LINE)
	if lc == nil then return nil end
	local stops = engine.vec(field(lc, "stops"))
	local n = engine.maxn(stops)
	local out = { key = tostring(line), line = line, n = n, total = 0, used = 0, laps = {}, sums = {}, lightrail = 0, modesUnread = 0 }
	local ok, list = pcall(function() return api.engine.system.transportVehicleSystem.getLineVehicles(line) end)
	local vehicles = ok and engine.vec(list) or {}
	out.vehicles = vehicles
	out.total = engine.maxn(vehicles)
	local tvs = {}
	for i = 1, out.total do
		tvs[i] = engine.getComp(vehicles[i], CT().TRANSPORT_VEHICLE) or false
		if out.carrier == nil and tvs[i] then out.carrier = carrierName(field(tvs[i], "carrier")) end
		-- freight only: every vehicle told, none with seats (an unreadable
		-- one counts as carrying passengers: the card then says nothing new)
		if tvs[i] then
			local p = carriesPassengers(tvs[i])
			if p ~= false then out.passengers = true end
			-- every vehicle, not the first alone: one light rail vehicle
			-- takes the line off (D-20261121-01)
			if carrierName(field(tvs[i], "carrier")) == "RAIL" then
				local lr = isLightrail(tvs[i])
				if lr == true then out.lightrail = out.lightrail + 1 end
				if lr == nil then out.modesUnread = out.modesUnread + 1 end
			end
		end
	end
	-- a line with no vehicle has no carrier to tell, and nothing to pay
	if out.carrier and not modes[out.carrier] then
		out.other = true
		return out
	end
	-- light rail counts as a tram: rated only where trams are
	if out.carrier == "RAIL" and out.lightrail > 0 and not modes.TRAM then
		out.other = "lightrail"
		return out
	end
	-- the super tier is a railway's: no light rail (where trams are rated
	-- it is, but as a tram) and no other carrier
	out.rail = out.carrier == "RAIL" and out.lightrail == 0
	if n < 2 or out.total == 0 then return out end
	local points = {}
	for i = 1, n do points[i] = stopPos(stops[i]) or false end
	out.points = points
	out.straight = model.straightLength(points)
	for i = 1, out.total do
		local tv = tvs[i] or nil
		local why = skipVehicle(tv)
		local lap, sum, newest, raised = nil, nil, nil, nil
		if not why then
			lap, sum, newest, raised = model.vehicleLap(engine.vec(field(tv, "lineStopDepartures")), engine.vec(field(tv, "sectionTimes")), n, now)
			if not lap then why = sum end
		end
		if why then
			excluded[why] = (excluded[why] or 0) + 1
		else
			out.used = out.used + 1
			out.laps[#out.laps + 1] = lap
			out.sums[#out.sums + 1] = sum
			if not out.newest or newest > out.newest then out.newest = newest end
			if raised then out.raised = (out.raised or 0) + 1 end
		end
	end
	out.lap = model.median(out.laps)
	out.sum = model.median(out.sums)
	out.speed = out.straight and model.speedKmh(out.straight, out.lap) or nil
	return out
end

-- where an edge starts and ends ({ x, y } each), as the vehicle drives it
-- (forward false: the other way). The base GUI's own function first, then
-- EdgeGeometry.calcPos, then the geometry's own points; the first that
-- works is kept per Lua state.
local endsMethod = nil
local function xyOf(v)
	local x, y = tonumber(field(v, "x")), tonumber(field(v, "y"))
	if x and y then return { x = x, y = y } end
	x, y = tonumber(field(v, 1)), tonumber(field(v, 2))
	if x and y then return { x = x, y = y } end
	return nil
end
local function geomEnds(g)
	local arc = field(g, "arc")
	local r, a0, da = tonumber(field(arc, "radius")), tonumber(field(arc, "startAngle")), tonumber(field(arc, "angle"))
	local c = xyOf(field(arc, "center"))
	if c and r and r > 0 and a0 and da and da ~= 0 then
		return { x = c.x + r * math.cos(a0), y = c.y + r * math.sin(a0) },
			{ x = c.x + r * math.cos(a0 + da), y = c.y + r * math.sin(a0 + da) }
	end
	for _, k in ipairs({ "cubicSpline", "cubicOffsetSpline", "straight" }) do
		local pos = field(field(g, k), "pos")
		local p0, p1 = xyOf(field(pos, 1)), xyOf(field(pos, 2))
		if p0 and p1 and (p0.x ~= 0 or p0.y ~= 0 or p1.x ~= 0 or p1.y ~= 0) then return p0, p1 end
	end
	return nil
end
local ENDS = {
	function(g)
		local r0 = api.engine.util.transport.calcPositionAndDirection(g, 0, true)
		local r1 = api.engine.util.transport.calcPositionAndDirection(g, 1, true)
		return xyOf(field(r0, 1)), xyOf(field(r1, 1))
	end,
	function(g)
		local r0, r1 = api.type.EdgeGeometry.calcPos(g, 0), api.type.EdgeGeometry.calcPos(g, 1)
		return xyOf(field(r0, 1)), xyOf(field(r1, 1))
	end,
	geomEnds,
}
local function edgeEnds(g, forward)
	local a, b
	for m = endsMethod or 1, #ENDS do
		local ok, p0, p1 = pcall(ENDS[m], g)
		if ok and p0 and p1 then
			endsMethod = m
			a, b = p0, p1
			break
		end
	end
	if not a then return nil end
	if forward == false then return b, a end
	return a, b
end

-- The route length (m) one moving vehicle of the line has for the section
-- it drives (MOVE_PATH path.edges, each edge's geometry length) against
-- the straight line of that section (model.routeSection: the section and
-- the edges in it are found from where the path runs, not from
-- stopIndex): { route, straight, ratio, from, to, edges, total, startGap,
-- endGap, stopIndex }, or nil and why not (for the log).
local function routeOf(sample)
	if not sample.points then return nil, "no stops" end
	local tns = {}
	local function edgeOf(id)
		local e, idx = tonumber(field(id, "entity")), tonumber(field(id, "index"))
		if not e or not idx then return nil end
		if tns[e] == nil then tns[e] = engine.getComp(e, CT().TRANSPORT_NETWORK) or false end
		local edges = tns[e] and field(tns[e], "edges")
		return edges and field(edges, idx + 1)
	end
	local enRoute = enumValue("TransportVehicleState", "EN_ROUTE")
	local why = "no vehicle en route"
	local tried = 0
	for i = 1, sample.total do
		if tried >= ROUTE_VEHICLES then break end
		local v = sample.vehicles[i]
		local tv = engine.getComp(v, CT().TRANSPORT_VEHICLE)
		local st = field(tv, "state")
		if tv and not skipVehicle(tv) and (enRoute == nil or st == enRoute) then
			tried = tried + 1
			local mp = engine.getComp(v, CT().MOVE_PATH)
			local items = engine.vec(field(field(mp, "path"), "edges"))
			local count = engine.maxn(items)
			if count == 0 or count > ROUTE_MAX_EDGES then
				why = "path of " .. count .. " edges"
			else
				local list = {}
				for k = 1, count do
					local item = items[k]
					local edge = edgeOf(field(item, 1) or field(item, "edgeId") or item)
					local g = field(edge, "geometry")
					local len = tonumber(field(g, "length"))
					local a, b = nil, nil
					-- not field(): it turns false (driven backwards) into nil
					local okD, fwd = pcall(function() return item[2] end)
					if not okD then fwd = nil end
					if len then a, b = edgeEnds(g, fwd) end
					if not len or not a then
						list = nil
						break
					end
					list[k] = { len = len, a = a, b = b }
				end
				if not list then
					why = "edges unreadable"
				else
					local stopIndex = tonumber(field(tv, "stopIndex"))
					local hint = stopIndex and (stopIndex % sample.n) + 1 or nil
					local res, reason, near = model.routeSection(list, sample.points, hint)
					if res then
						res.stopIndex = stopIndex
						return res
					end
					why = reason == "off" and near and string.format("path ends %s m / %s m from the nearest section's stops %d->%d",
						string.format("%.0f", near.startGap), string.format("%.0f", near.endGap), near.from, near.to) or tostring(reason)
				end
			end
		end
	end
	return nil, why
end

-- the lap from the line's frequency (vanilla's line window: interval =
-- 1 / getMaxFrequency s) x vehicles, game s; nil when it cannot be read
local function frequencyLap(line, vehicles)
	local ok, f = pcall(function() return api.engine.util.line.getMaxFrequency(line) end)
	f = ok and tonumber(f) or nil
	if not f or f < 0.0001 or not vehicles or vehicles <= 0 then return nil end
	return vehicles / f
end

------------------------------------------------------------------------
-- the month
------------------------------------------------------------------------

local function num(v, fmt)
	v = tonumber(v)
	if not v then return "-" end
	return string.format(fmt or "%.0f", v)
end

local function countsText(t)
	local keys = {}
	for k in pairs(t) do keys[#keys + 1] = k end
	table.sort(keys)
	local out = {}
	for _, k in ipairs(keys) do out[#out + 1] = k .. " " .. tostring(t[k]) end
	return #out > 0 and table.concat(out, ", ") or "none"
end

local function logMonth(ctx, month, y, r, th, samples, excluded, counts, seconds)
	-- the tiers (D-20261121-01) after the line as it was, so a reader of the
	-- older fields finds them where they were
	local superText = th.super and string.format("super %s km/h %s (railways only)", num(th.super), model.pctText(model.SUPER_MULT))
		or string.format("super closed until %d", model.SUPER_YEAR)
	ctx.log.info(string.format("month %s (year %s, %s): thresholds car %d km/h x %s = limited %s%s / express %s km/h | lines %d (rated kind %d, measured %d: limited %d, express %d; freight only %d; same departures as last month %d) | vehicles used %d, not used: %s | %d s | tiers: super %d (%s), limited %s, express %s | light rail lines left out %d, vehicles with unreadable modes %d",
		tostring(month), tostring(y), tostring(r), th.car, model.coefText(th.coef), num(th.limited, "%.1f"), model.isFloor(th) and " (floor)" or "", num(th.express, "%.1f"),
		counts.lines, counts.eligible, counts.measured, counts.limited, counts.express, counts.freight, counts.repeated, counts.used, countsText(excluded), seconds,
		counts.super, superText, model.pctText(th.limitedMult), model.pctText(model.EXPRESS_MULT), counts.lightrail, counts.modesUnread))
	-- the lines nearest (or past) their threshold, for the factor: the
	-- straight-line speed, the route length of one section where it could
	-- be read, the lap with stops, the lap from the frequency, the sum of
	-- sectionTimes (unit unknown) and the vehicles
	local list = {}
	for _, smp in ipairs(samples) do
		if smp.rec and smp.rec.v and smp.rec.v >= LOG_MIN_RATIO * th.limited then list[#list + 1] = smp end
	end
	table.sort(list, function(a, b) return a.rec.v > b.rec.v end)
	if #list == 0 then return end
	local parts = {}
	for i = 1, math.min(#list, LOG_LINES) do
		local smp = list[i]
		local route = "route - (" .. tostring(smp.routeWhy or "not read") .. ")"
		if smp.route then
			local r = smp.route
			route = string.format("route section %d->%d %s m / straight %s m = x%.2f (%d of %d edges, ends %s m / %s m from the stops, stopIndex %s) -> route speed %s km/h",
				r.from, r.to, num(r.route), num(r.straight), r.ratio, r.edges, r.total, num(r.startGap), num(r.endGap),
				tostring(r.stopIndex), num(smp.speed and smp.speed * r.ratio, "%.1f"))
		end
		local fresh = smp.repeated and " (no departure since last month: last value kept)" or ""
		local raised = smp.raised and string.format(", %d in a lap longer than the departures say", smp.raised) or ""
		parts[#parts + 1] = string.format("%s #%s %s: %s km/h (this month %s%s, x%.2f of limited) straight %s m, %d stops | lap with stops %s s, lap from frequency %s s, sectionTimes sum %s | vehicles %d/%d%s | %s | fare %s",
			engine.nameOf(smp.line), smp.key, smp.rec.tier or "none", num(smp.rec.v, "%.1f"), num(smp.rec.raw, "%.1f"), fresh, smp.rec.v / th.limited,
			num(smp.straight), smp.n, num(smp.lap and smp.lap / 1000, "%.1f"), num(smp.freqLap, "%.1f"), num(smp.sum, "%.1f"),
			smp.used, smp.total, raised, route, model.pctText(smp.rec.m))
	end
	ctx.log.info(string.format("month %s top %d of %d lines at %.0f%%+ of the threshold: %s", tostring(month), #parts, #list,
		LOG_MIN_RATIO * 100, table.concat(parts, " || ")))
end

local function round1(v)
	return v and math.floor(v * 10 + 0.5) / 10 or nil
end

local function measure(ctx, s, month)
	-- without a year the threshold would be 1900's (the floor) and might
	-- be off by decades: the month waits for a readable year
	if not year() then return false end
	local t0 = os.time()
	local now = engine.gameTime()
	local y = year()
	local r = region.current(ctx.peek and ctx.peek("era_and_region"))
	local th = model.thresholds(y, r, ctx.options.coef)
	local modes = model.MODES[ctx.options.modes] or model.MODES[model.DEFAULT_MODE]
	local ok, list = pcall(function() return api.engine.system.lineSystem.getLines() end)
	local lines = ok and engine.vec(list) or {}
	local old = type(s.lines) == "table" and s.lines or {}
	local newLines, express, other, freight = {}, {}, {}, {}
	local excluded = {}
	local counts = { freight = 0, lines = 0, eligible = 0, measured = 0, super = 0, limited = 0, express = 0, used = 0, repeated = 0,
		lightrail = 0, modesUnread = 0 }
	local samples = {}
	for i = 1, engine.maxn(lines) do
		local line = lines[i]
		local smp = line ~= nil and sampleLine(line, now, excluded, modes) or nil
		if smp then
			counts.lines = counts.lines + 1
			counts.modesUnread = counts.modesUnread + (smp.modesUnread or 0)
			if smp.other then
				-- "lightrail" kept as the reason (the line window's note);
				-- true for the setting, as saves before it have
				other[smp.key] = smp.other == "lightrail" and "lightrail" or true
				if smp.other == "lightrail" then counts.lightrail = counts.lightrail + 1 end
			else
				counts.eligible = counts.eligible + 1
				local prevRec = old[smp.key]
				local speed = smp.speed
				-- the same departures as last month: not a sample
				if speed and not model.newSample(prevRec, smp.newest, smp.raised) then
					speed, smp.repeated = nil, true
					counts.repeated = counts.repeated + 1
				end
				local rail = smp.rail == true or (smp.carrier == nil and type(prevRec) == "table" and prevRec.rail == true)
				local rec = model.lineMonth(prevRec, speed, month, model.forLine(th, rail))
				if speed then
					counts.measured = counts.measured + 1
					counts.used = counts.used + smp.used
				end
				if rec and smp.total > 0 and not smp.passengers then
					freight[smp.key] = true
					counts.freight = counts.freight + 1
				end
				if rec then
					-- nd: the newest departure counted (game ms), to tell next
					-- month's sample from a repeat
					local nd = speed and smp.newest or (type(prevRec) == "table" and tonumber(prevRec.nd)) or nil
					-- rail: a railway line, the super tier's (the line window's
					-- bar and notes read it)
					-- (a line left without vehicles has no carrier to tell:
					-- last month's word while its value is kept)
					newLines[smp.key] = { v = round1(rec.v), raw = round1(rec.raw), at = rec.at, tier = rec.tier, m = rec.m, nd = nd, rail = rail or nil }
					if rec.m > 1 then express[smp.key] = rec.m end
					if rec.tier == "super" then counts.super = counts.super + 1 end
					if rec.tier == "limited" then counts.limited = counts.limited + 1 end
					if rec.tier == "express" then counts.express = counts.express + 1 end
					smp.rec = rec
					samples[#samples + 1] = smp
				end
			end
		end
	end
	-- the figures for the factor, on the lines the log shows
	table.sort(samples, function(a, b) return a.rec.v > b.rec.v end)
	for i = 1, math.min(#samples, ROUTE_LINES) do
		local smp = samples[i]
		if smp.rec.v >= LOG_MIN_RATIO * th.limited then
			local okR, res, why = pcall(routeOf, smp)
			smp.route = okR and res or nil
			smp.routeWhy = not okR and ("error: " .. tostring(res)) or why
			smp.freqLap = frequencyLap(smp.line, smp.total)
		end
	end
	s.month, s.lines, s.express, s.other, s.freight = month, newLines, express, other, next(freight) and freight or nil
	s.th = { car = th.car, coef = th.coef, limited = round1(th.limited), express = round1(th.express), floor = th.floor, year = y,
		limitedMult = th.limitedMult, super = th.super }
	-- the month line's numbers for the telemetry recorder (it reads this
	-- small table; the flattened state cuts the lines map), also for a
	-- month with no line (nothing eligible): then the counts read 0
	local v = {}
	for k, x in pairs({ lines = counts.lines, eligible = counts.eligible, measured = counts.measured, limited = counts.limited,
		express = counts.express, freight = counts.freight, repeated = counts.repeated, used = counts.used,
		car_kmh = th.car, coef = th.coef, limited_kmh = th.limited, express_kmh = th.express, year = y,
		-- 1 while the floor sets limited_kmh (it is then not car x coef)
		floor = th.floor and 1 or 0,
		-- the tiers' multipliers of the month (the limited one by era), the
		-- super tier (super_kmh 0 before it opens), the lines with it, and
		-- the railway lines left out for light rail
		super = counts.super, super_kmh = th.super or 0, super_open = th.super and 1 or 0,
		express_mult = model.EXPRESS_MULT, limited_mult = th.limitedMult, super_mult = model.SUPER_MULT,
		lightrail = counts.lightrail, modes_unread = counts.modesUnread }) do
		x = tonumber(x)
		if x ~= nil and x == x then v[k] = x end
	end
	s.month_summary = { month = month, v = v }
	ctx.state:set(s)
	local seconds = os.time() - t0
	if counts.eligible > 0 then logMonth(ctx, month, y, r, th, samples, excluded, counts, seconds) end
	ctx.log.over("month seconds", seconds, SLOW_SECONDS, counts.lines .. " lines")
end

------------------------------------------------------------------------
-- fares
------------------------------------------------------------------------

-- per worker, rebuilt from the state once a second (the fare event is
-- frequent and a state read copies the slice): { [line key] = multiplier }
local cache, cacheAt = nil, nil

local function ratings(ctx)
	local t = os.time()
	if cache and cacheAt == t then return cache end
	local s = ctx.state:get()
	cache, cacheAt = type(s.express) == "table" and s.express or {}, t
	return cache
end

local function fare(ctx, param)
	local map = ratings(ctx)
	if next(map) == nil then return nil end
	local items = engine.vec(param)
	local out, any = {}, false
	for i = 1, engine.maxn(items) do
		local line = field(items[i], "lineEntity")
		local m = line ~= nil and tonumber(map[tostring(line)]) or nil
		if m and m > 0 and m ~= 1 then out[i], any = m, true end
	end
	return any and out or nil
end

------------------------------------------------------------------------
-- game script
------------------------------------------------------------------------

-- per worker, only to skip work: the month this worker saw measured, and
-- the game time it last saw (a load that turns the clock back, another
-- save, looks at the state again)
local knownMonth, lastNow = nil, nil

local function init(_ctx)
	return {}
end

F.gameScript = {
	events = { FARE, EV_READ, EV_VEHICLE },
	-- month: the last month measured; lines: { [line] = { v (km/h,
	-- smoothed), raw (this month's), at (month of the last sample), tier
	-- ("super" from D-20261121-01 on), m, rail (a railway line) } };
	-- express: { [line] = multiplier } of the rated ones (what the fares
	-- read); other: { [line] = true (the setting) or "lightrail" } lines
	-- not rated; th: the month's thresholds (what the line window shows;
	-- limitedMult and super added, read from car / year when missing).
	-- The fields only added: a save of before reads as it did
	stateVersion = 1,
	init = init,
	update = function(ctx, _dt)
		local now = engine.gameTime()
		if now and lastNow and now < lastNow then knownMonth = nil end
		lastNow = now
		local month = monthOf(now)
		if not month or knownMonth == month then return end
		local s = ctx.state:get()
		if ctx.state:broken() then
			knownMonth = month
			return
		end
		if tonumber(s.month) ~= month and measure(ctx, s, month) == false then return end
		knownMonth = month
	end,
	handleEvent = function(ctx, _src, id, name, param)
		if name ~= FARE or id ~= PASSENGERS then return nil end
		return fare(ctx, param)
	end,
	-- the ratings go: no line pays more once the feature is off
	onDisable = function(ctx)
		ctx.state:set(init(ctx))
		cache, cacheAt, knownMonth, lastNow = nil, nil, nil, nil
	end,
}

------------------------------------------------------------------------
-- GUI: the line window's card
------------------------------------------------------------------------

local function fill(s, ...)
	local args = { ... }
	return (tostring(s):gsub("{(%d+)}", function(i) local v = args[tonumber(i)] return v ~= nil and tostring(v) or "" end))
end

-- the setting's carriers (model.MODES)
local function modesOf(ctx)
	return model.MODES[ctx.options.modes] or model.MODES[model.DEFAULT_MODE]
end

-- A line's estimate (model.estimate), read on the spot as the month reads
-- the line (sampleLine: the same vehicles counted, the same laps), kept
-- EST_SECONDS per line: { [line key] = { at, est } }
local estimates = {}
-- the slowest estimate logged per line (ms)
local slowest = {}

local function estimateOf(ctx, line)
	local key = tostring(line)
	local t = clock.now()
	local e = estimates[key]
	if e and t and t >= e.at and t - e.at < EST_SECONDS then return e.est end
	local now = engine.gameTime()
	if not now then return nil end
	local t0 = perf.now()
	local excluded = {}
	local ok, smp = pcall(sampleLine, line, now, excluded, modesOf(ctx))
	local est = nil
	-- a freight-only line pays no surcharge: no estimate, also before the
	-- month has told it (the vehicles read now)
	if ok and smp and not smp.other and not (smp.total > 0 and not smp.passengers) then
		-- the lap from the frequency only when no train ran a lap (one read
		-- more, for lines just opened), and only with trains running: not
		-- stopped, in a depot or without a path. The interval is between
		-- those running, so the lap is the interval x their number
		local running = smp.total - (excluded.gone or 0) - (excluded.stopped or 0) - (excluded.depot or 0) - (excluded.noPath or 0)
		local freq = (not smp.speed and smp.straight and running > 0) and frequencyLap(line, running) or nil
		smp.total = running
		est = model.estimate(smp, freq)
		if est then est.rail = smp.rail == true end
	end
	if t then
		local n = 0
		for k, x in pairs(estimates) do
			if t < x.at or t - x.at >= EST_SECONDS then estimates[k] = nil else n = n + 1 end
		end
		if n >= EST_LINES then estimates = {} end
		estimates[key] = { at = t, est = est }
	end
	local t1 = t0 and perf.now() or nil
	if t1 then
		-- once per line and each time it is slower than before: an open
		-- window reads every few seconds
		local ms = math.floor((t1 - t0) / 100 + 0.5) / 10
		if ctx.log.over("estimate ms", ms, math.max(EST_SLOW_MS, slowest[key] or 0), string.format("line %s, %s vehicles, %s stops", key,
			tostring(ok and smp and smp.total or "?"), tostring(ok and smp and smp.n or "?"))) then
			slowest[key] = ms
		end
	end
	return est
end

-- the card of line from the saved slice s; ctx for the fallback thresholds;
-- withEstimate: the line window's estimate too
local function lineInfo(ctx, s, line, lang, withEstimate)
	local key = tostring(line)
	s = type(s) == "table" and s or {}
	local th = type(s.th) == "table" and tonumber(s.th.limited) and s.th or nil
	if not th then
		local y = year()
		if not y then return nil end
		th = model.thresholds(y, region.current(ctx.peek and ctx.peek("era_and_region")), ctx.options.coef)
	end
	local other = type(s.other) == "table" and s.other[key] or nil
	local rec = type(s.lines) == "table" and s.lines[key] or nil
	local info = {
		rec = rec,
		th = th,
		eligible = not other,
		why = other == "lightrail" and "lightrail" or nil,
		freight = type(s.freight) == "table" and s.freight[key] == true,
	}
	-- a kind of line not rated and a freight line show no estimate
	if withEstimate and info.eligible and not info.freight then info.est = estimateOf(ctx, line) end
	-- a railway line (the super tier's): the month's word, else (not rated
	-- yet) the estimate's reading of now
	info.superOk = (type(rec) == "table" and rec.rail == true) or (rec == nil and type(info.est) == "table" and info.est.rail == true)
	local function tr(k) return text.get(F.id, k, F.strings[k], lang) end
	return model.lineView(info, tr, fill)
end

-- the vehicle window's card of vehicle (model.vehicleView): { fare = the
-- card } or { fare = false } (no card)
local function vehicleInfo(ctx, s, vehicle, lang)
	local v = tonumber(vehicle)
	local tv = v and engine.getComp(v, CT().TRANSPORT_VEHICLE) or nil
	if not tv then return { fare = false } end
	local function tr(k) return text.get(F.id, k, F.strings[k], lang) end
	local carrier = carrierName(field(tv, "carrier"))
	local line = tonumber(field(tv, "line"))
	if line and (line < 0 or engine.getComp(line, CT().LINE) == nil) then line = nil end
	-- the kind by the vehicle's carrier and the setting of now; a carrier
	-- that cannot be read: the month's word on its line ("other"). A line
	-- the month rated as another kind gets no card either (vehicleView)
	local kind
	if carrier then
		local modes = modesOf(ctx)
		kind = modes[carrier] == true
		-- a light rail vehicle counts as a tram (sampleLine); unreadable
		-- modes: a railway's, as there
		if kind and carrier == "RAIL" and not modes.TRAM and isLightrail(tv) == true then kind = false end
	else
		kind = not (line and type(s) == "table" and type(s.other) == "table" and s.other[tostring(line)])
	end
	local view = nil
	if kind and line then view = lineInfo(ctx, s, line, lang, false) end
	local c = model.vehicleView({ kind = kind, line = line, lineName = line and engine.nameOf(line) or nil, view = view }, tr, fill)
	if c and c.line then c.line.tip = tr("vehicle_line_tip") end
	return { fare = c or false }
end

-- by base's clock (core/clock.lua). Reading only api.gui.util (before
-- 740529e), gui.update counted no time and fired no tick: an open line
-- window's card stayed as it was read on mount (in game 2026-11-23,
-- super150). Without a clock: by frames, so the open cards still read again
local tick = clock.ticker(TICK_SECONDS, TICK_FRAMES)

F.gui = {
	update = function(_ctx)
		if not tick() then return end
		pcall(function() api.gui.fireReactEvent(EV_TICK, {}) end)
	end,
	handleEvent = function(ctx, _src, _id, name, param)
		if type(param) ~= "table" then return nil end
		if name == EV_READ and param.line ~= nil then
			local s = ctx.gameState and ctx.gameState:get() or nil
			return lineInfo(ctx, s, param.line, text.language(), true)
		end
		if name == EV_VEHICLE and param.entity ~= nil then
			local s = ctx.gameState and ctx.gameState:get() or nil
			return vehicleInfo(ctx, s, param.entity, text.language())
		end
		return nil
	end,
}

return F
