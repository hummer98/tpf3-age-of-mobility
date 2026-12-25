-- Vehicle emission values for the Age of Mobility Rework: drive class base
-- values x kind scale x year factor (+ speed/size/locomotive power factors),
-- with a few hand exceptions. Pure Lua 5.2 (no api, no LuaJIT-only
-- functions): build_vehicle_values.lua copies this file into the mod
-- (content/features/vehicle_emissions/model.lua), whose loadModel modifier
-- uses it for vehicles that are not in the generated table (other mods').
--
-- Engine side (mechanics probe G1/C2, 2026-11-15): a vehicle emits
--   idle + speed * (v / vmax) + power * (share of its power in use)
-- for pollution and noise separately, read from the model's
-- metadata.emissions = { pollution = {idle,speed,power}, noise = {...} };
-- our loadModel modifier runs after base's score conversion, so writing
-- those fields wins.
local M = {}

-- Year factor: one calendar axis for every class (YEAR_AXIS), falling
-- linearly by at most YEAR_DROP from the first to the last year. A shared
-- axis keeps a class change a pure step of the base values: with a factor
-- per class span, the end of an old class (already x0.6) could sit below the
-- start of the next one, so the change of drive went up instead of down
-- (review 2026-11-16: petrol -> diesel bus, steam -> diesel ship, early ->
-- late jet). Pollution falls more than noise: exhaust treatment improved
-- faster than engine and rolling noise.
M.YEAR_AXIS = { 1850, 2030 }
M.YEAR_DROP = { pollution = 0.5, noise = 0.35 }

-- Stepped year factors at technical or regulatory milestones, on top of the
-- linear one (or in its place: replace = true). A vehicle introduced in or
-- after `from` gets the factor of the last step it reached. The years are
-- the "mood of the era", announced by the decade introductions, not the
-- exact years of real regulations (D-20261116-58: "the player starts
-- reacting when a decade event says it gets stricter").
--   combustion_road: road combustion vehicles' pollution (D-20261116-58,
--     petrol and diesel as one class since D-20261116-59)
--   combustion_rail: diesel trains, later and smaller (D-20261116-58: no
--     tuning to keep them clean, a town line should be electrified)
--   electric_noise: electric vehicles' noise falls non-linearly with the
--     traction technology (D-20261116-56: choppers 1970, VVVF 1990,
--     permanent magnet motors 2010); it replaces the linear noise factor
--   combustion_noise: combustion engines' noise (road, tram, locomotive,
--     railcar; ships and aircraft have classes of their own) falls a
--     little more than the linear factor, in steps (D-20261129-09 addendum:
--     "as time goes on diesel gets cleaner and quieter"): the
--     linear factor alone took it from 0.90 in 1900 to 0.67 in 2020, a
--     smaller fall than electric's 0.5. On top of the linear factor, the
--     same years in every region
-- group: the decade introduction lines of era_and_region (texts.lua):
-- every step, the noise ones too, is told in the introduction of its
-- decade (D-20261116-58; the combustion noise lines D-20261129-17).
-- All values provisional.
--   regions: steps of a region where they differ from `steps` (Europe's,
--     the default region of era_and_region). D-20261116-64: in North
--     America and Japan diesel in town was a pollution problem a decade
--     earlier ("in 1990 a diesel in town would have been a pollution issue
--     outside the most rural towns, in Japan"), so their road steps come
--     ten years before Europe's.
M.REGIONS = { "europe", "north_america", "japan" }
M.DEFAULT_REGION = "europe"
M.STEPS = {
	{ id = "combustion_road", group = "road", metric = "pollution", classes = { combustion = true },
		kinds = { bus = true, truck = true },
		-- the second step 0.2, not 0.3 (option A, 2026-11-16): from it
		-- on a new bus is cleaner per passenger than a diesel locomotive
		-- with coaches (Europe from the 2000s, about 1.14x; with 0.3 the
		-- train stayed at 0.76x). North America and Japan take the same
		-- second step, so the same relation holds there from the 1990s
		-- (about 1.42x; with 0.3 it was 0.95x): the regions differ only in
		-- when, not in how far
		steps = { { from = 1990, f = 0.6 }, { from = 2000, f = 0.2 }, { from = 2010, f = 0.1 } },
		regions = {
			north_america = { { from = 1980, f = 0.6 }, { from = 1990, f = 0.2 }, { from = 2000, f = 0.1 } },
			japan = { { from = 1980, f = 0.6 }, { from = 1990, f = 0.2 }, { from = 2000, f = 0.1 } },
		} },
	-- D-20261116-64: smaller than the first draft (0.6 / 0.4); with the
	-- road's second step at 0.2 a locomotive with six coaches is dirtier
	-- per passenger than a new bus from the road's second step on
	{ id = "combustion_rail", group = "rail", metric = "pollution", classes = { combustion = true },
		kinds = { locomotive = true, railcar = true, tram = true },
		steps = { { from = 2000, f = 0.8 }, { from = 2010, f = 0.6 } } },
	{ id = "electric_noise", group = "electric", metric = "noise", classes = { electric = true, battery = true },
		replace = true,
		steps = { { from = 1970, f = 0.85 }, { from = 1990, f = 0.6 }, { from = 2010, f = 0.5 } } },
	{ id = "combustion_noise", group = "combustion_noise", metric = "noise", classes = { combustion = true },
		steps = { { from = 1970, f = 0.9 }, { from = 1990, f = 0.8 }, { from = 2010, f = 0.7 } } },
}

-- the steps of a rule in region (nil or unknown: the default steps)
function M.stepsOf(rule, region)
	return (rule.regions and region and rule.regions[region]) or rule.steps
end

-- the factor of one step rule for year in region (1 before its first step)
function M.stepFactor(rule, year, region)
	local y, f = tonumber(year) or 0, 1
	for _, s in ipairs(M.stepsOf(rule, region)) do
		if y >= s.from then f = s.f end
	end
	return f
end

-- Locomotives: the engine multiplies the power term by the share of the
-- vehicle's own power in use (G1: a bus accelerating adds about its whole
-- power coefficient, which would be hundreds of times larger if the term
-- took kW), so a 7000 kW locomotive at full power would emit what a 1000 kW
-- one does. The power term of a locomotive is therefore scaled by its rated
-- power (one big locomotive ~ two small ones; noise as sound intensity, so
-- twice the power is +3 dB). Idle is not scaled (a standing locomotive's
-- noise and smoke do not follow its size), and buses, multiple units and
-- trams get none (decision relayed 2026-11-16). ref = median locomotive
-- power of vehicle_inventory.csv; the clamp keeps the 60 kW engines of the
-- 1850s and the 9600 kW ones sane.
M.LOCO_POWER = { ref = 1650, clamp = { 0.25, 4 } }

-- Base values in "road vehicle units" (a bus-sized road vehicle at the class's
-- first year; vanilla diesel bus at cruise is about pollution 13 / noise 31).
-- span = the era of the class (shown in the preview; the year factor uses
-- the shared YEAR_AXIS). Values are provisional: the
-- overall size is set later by one multiplier measured in the game.
M.CLASSES = {
	{ id = "steam", ja = "蒸気", group = "land", span = { 1850, 1960 },
		pollution = { idle = 10, speed = 3, power = 12 }, noise = { idle = 14, speed = 12, power = 24 },
		why = "石炭の煙。火は止まっていても燃えている（idle 大）、負荷で黒煙（power 大）。排気音は負荷で大きい。バニラは蒸気が電気より低かった（逆転）" },
	{ id = "horse", ja = "馬", group = "land", span = { 1850, 1930 },
		pollution = { idle = 3, speed = 0.5, power = 0.5 }, noise = { idle = 3, speed = 12, power = 1 },
		why = "糞尿は走らなくても出る（idle）。蹄と鉄輪の音は速さに比例。1890年代の都市の馬糞問題" },
	-- Petrol and diesel are one class (decision 2026-11-16: next to
	-- steam or electric the difference is tiny). The 1970 step of the former
	-- early -> late diesel classes is gone with it: the regulation steps
	-- (M.STEPS) now carry the cleaner engines, announced by decade, and a
	-- second pollution step in 1970 would only blur them. The noise step of
	-- 1970 (combustion_noise in M.STEPS) is another matter: a noise step,
	-- announced by decade like the electric ones, whose years it takes.
	{ id = "combustion", ja = "内燃機関（ガソリン・ディーゼル）", group = "land", span = { 1885, 2030 },
		pollution = { idle = 7, speed = 3, power = 9.5 }, noise = { idle = 12, speed = 20, power = 15 },
		why = "ガソリンとディーゼルを1つに（蒸気や電気と比べると差は小さい）。負荷で黒煙（power 大）、高回転・高速域で騒音が大きい（speed 大）。道路の車両は1990・2000・2010年の規制の節目で公害が段階的に下がり、鉄道は2000・2010年に遅れて小さく下がる" },
	{ id = "electric", ja = "電気（架線・第三軌条）", group = "land", span = { 1890, 2030 },
		pollution = { idle = 0, speed = 0.15, power = 0 }, noise = { idle = 2, speed = 10, power = 3 },
		why = "沿線では燃やさない（発電所の分は数えない）。公害はブレーキ・車輪の粉だけ。騒音は転がり音とモーター音で、止まっているとほぼ無音" },
	{ id = "battery", ja = "バッテリー", group = "land", span = { 2010, 2040 },
		pollution = { idle = 0, speed = 0.15, power = 0 }, noise = { idle = 1.5, speed = 7, power = 2 },
		why = "電気と同じく公害ほぼゼロ。ゴムタイヤの道路車両なので鉄輪より転がり音が小さい" },
	{ id = "unpowered", ja = "動力なし（客車・貨車・付随車）", group = "land", span = { 1850, 2030 },
		pollution = { idle = 0, speed = 0.1, power = 0 }, noise = { idle = 0.5, speed = 5, power = 0 },
		why = "バニラは公害 idle 1.625（score 5）を全車に付けていた。燃やさないので公害はほぼゼロ、騒音は転がり音（速さに比例）だけ。編成の転がり音が機関車の方式の差を消さないよう、電気の speed 10 の半分" },
	{ id = "ship_steam", ja = "船・蒸気", group = "water", span = { 1850, 1930 },
		pollution = { idle = 10, speed = 4, power = 10 }, noise = { idle = 20, speed = 15, power = 20 },
		why = "石炭焚きの汽船。煙が多い。往復蒸気機関は内燃より静か" },
	{ id = "ship_diesel", ja = "船・ディーゼル", group = "water", span = { 1930, 2030 },
		pollution = { idle = 7, speed = 3, power = 9 }, noise = { idle = 25, speed = 15, power = 20 },
		why = "重油の内燃船。蒸気船より煙は少ないが機関音は大きい。2000年代から排出規制（IMO）" },
	{ id = "ship_hover", ja = "船・ホバークラフト", group = "water", span = { 1960, 2030 },
		pollution = { idle = 6, speed = 3, power = 9 }, noise = { idle = 40, speed = 20, power = 40 },
		why = "浮上用ファンとプロペラで非常にうるさい（その他の船）。速いので speed は速さの補正で大きくなる分、基準は控えめ" },
	{ id = "ship_battery", ja = "船・電気（バッテリー）", group = "water", span = { 2020, 2040 },
		pollution = { idle = 0, speed = 0.1, power = 0 }, noise = { idle = 5, speed = 8, power = 4 },
		why = "電池・太陽光の船。公害ほぼゼロ、水を切る音とモーター音だけ" },
	{ id = "prop_piston", ja = "プロペラ機（ピストン）", group = "air", span = { 1915, 1960 },
		pollution = { idle = 10, speed = 10, power = 70 }, noise = { idle = 300, speed = 75, power = 380 },
		why = "レシプロのプロペラ機とヘリ。バニラの空の値の形（power が idle の約8倍＝離陸）を残す" },
	{ id = "gas_turbine", ja = "ガスタービン（ターボプロップ・ターボシャフト）", group = "air", span = { 1950, 2030 },
		pollution = { idle = 8, speed = 8, power = 60 }, noise = { idle = 280, speed = 70, power = 350 },
		why = "ターボプロップ機とタービンのヘリ。大きなピストン機関より燃焼がきれいで振動・騒音も小さい" },
	{ id = "jet_early", ja = "ジェット（初期：ターボジェット・低バイパス）", group = "air", span = { 1950, 1975 },
		pollution = { idle = 25, speed = 25, power = 180 }, noise = { idle = 480, speed = 120, power = 600 },
		why = "初期のジェットは燃費が悪く非常にうるさい（騒音規制 ICAO Chapter 2 の前）" },
	{ id = "jet_late", ja = "ジェット（後期：高バイパス ターボファン）", group = "air", span = { 1970, 2030 },
		pollution = { idle = 18, speed = 18, power = 130 }, noise = { idle = 330, speed = 85, power = 420 },
		why = "高バイパス化で騒音が大きく下がった（ICAO Chapter 3〜4）。初期ジェットから段差" },
	-- provisional: whether the NextGen VTOL is electric or a gas turbine
	-- awaits a decision; electric is the recommendation it stands on
	{ id = "air_electric", ja = "電動の航空機（eVTOL、仮）", group = "air", span = { 2025, 2040 },
		pollution = { idle = 0, speed = 0.5, power = 0 }, noise = { idle = 150, speed = 50, power = 200 },
		why = "電池とモーターのティルトローター（仮置き：ガスタービンか電動かは未回答、おすすめの電動で）。燃やさないので公害はほぼゼロ。ローターの音は残るので、騒音はタービンのヘリの約半分" },
}
M.CLASS = {}
for i, c in ipairs(M.CLASSES) do c.order = i; M.CLASS[c.id] = c end

-- Size of a kind relative to a bus (pollution, noise). From vanilla medians
-- at cruise (vehicle_inventory.csv): a locomotive emits about 1.5x a bus in
-- pollution and 2.5x in noise, a powered multiple-unit car about 1x / 2x;
-- trams and buses compete in the same streets and get the same scale so the
-- drive decides between them, not the kind.
M.KIND = {
	locomotive = { pollution = 1.5, noise = 2.5, vref = 120, ja = "機関車" },
	railcar = { pollution = 1.0, noise = 2.0, vref = 120, ja = "電車・気動車の車両" },
	rail_unpowered = { pollution = 1.0, noise = 2.0, vref = 120, ja = "客車・貨車" },
	tram = { pollution = 1.0, noise = 1.0, vref = 50, ja = "路面電車" },
	tram_unpowered = { pollution = 1.0, noise = 1.0, vref = 50, ja = "路面電車の付随車" },
	bus = { pollution = 1.0, noise = 1.0, vref = 50, ja = "バス" },
	truck = { pollution = 1.0, noise = 1.0, vref = 60, ja = "トラック" },
	ship = { pollution = 1.0, noise = 1.0, vref = 30, ja = "船" },
	plane = { pollution = 1.0, noise = 1.0, vref = 500, ja = "飛行機" },
	helicopter = { pollution = 0.8, noise = 1.0, vref = 250, ja = "ヘリコプター" },
}

-- The engine scales the speed term by v / vmax, so a fast vehicle at city
-- speed would emit less than a slow one at the same speed. Multiplying the
-- speed coefficient by vmax / vref makes the term follow the real speed
-- (speed * v / vref); clamped so the extremes stay sane.
M.SPEED_FACTOR_CLAMP = { 0.5, 3 }

-- Ships and planes span a huge size range (8 to 400 seats) and do not
-- compete with each other in the streets, so they get a size factor:
-- sqrt(power / 1000 kW) for ships, sqrt(thrust / 100 kN) for planes.
-- Helicopters get none: their thrust values in the game do not follow size
-- (EC120 180 kN, Bell 206L 25 kN), so the factor would invert.
-- Land vehicles get none: a size factor would make the small old tram the
-- quietest again, the very problem this table is meant to fix.
M.SIZE = {
	ship = { field = "power_kW", ref = 1000, clamp = { 0.5, 2 } },
	plane = { field = "thrust_kN", ref = 100, clamp = { 0.4, 2.5 } },
}

-- Drive by name where the inventory has none (ships, aircraft). Keys are
-- model base names (file name without .mdl). The petrol road vehicles of
-- the former gasoline class need no entry since petrol and diesel are one
-- class (their DIESEL field now gives the same class). Provisional, awaiting
-- a decision: the Stadler Eurodual (diesel + electric) stays electric by its
-- engine field (the recommendation; under the wire it runs as electric).
local NAMED = {
	-- aircraft
	junkers_f_13 = "prop_piston", vickers_victoria = "prop_piston", fokker_f_vii_a = "prop_piston",
	junkers_ju_52 = "prop_piston", douglas_dc3 = "prop_piston", curtiss_c46_commando = "prop_piston",
	douglas_dc4 = "prop_piston", bristol_freighter = "prop_piston", super_connie = "prop_piston",
	super_connie_cargo = "prop_piston", bell_47 = "prop_piston", piasecki_h21 = "prop_piston",
	canadair_cl_44 = "gas_turbine", hercules_l100 = "gas_turbine", short_330 = "gas_turbine",
	bombardier_q400 = "gas_turbine", bombardier_dhc_8_402pf = "gas_turbine",
	de_havilland_comet_4b = "jet_early", convair_cv_990 = "jet_early",
	-- the Deluxe Upgrade Pack DLC's Concorde (1980 in the game,
	-- D-20261125-09): a turbojet with afterburners, as loud as the first
	-- jets, which the year rule would take for a high-bypass jet (the class
	-- sets its pollution too: early jets burn more). By base name like the
	-- others, so another mod's concorde.mdl is an early jet as well
	concorde = "jet_early",
	-- ships
	hovercraft_ap1_88 = "ship_hover", oita_hovercraft = "ship_hover",
	yara_birkeland = "ship_battery", solar_shuttle = "ship_battery",
	-- provisional (see air_electric): the NextGen VTOL is taken as electric
	leonardo_aw609 = "air_electric",
}
M.NAMED = NAMED

local function baseName(file)
	return (tostring(file):match("([^/:]+)%.mdl$")) or tostring(file)
end
M.baseName = baseName

local function num(v) return tonumber(v) or 0 end
local function round3(x) return math.floor(x * 1000 + 0.5) / 1000 end

-- kind key of an inventory row
function M.kindOf(row)
	local carrier, kind, power = row.carrier, row.kind or "", num(row.power_kW)
	if carrier == "air" then return (row.kind_note == "helicopter" or kind == "other") and "helicopter" or "plane" end
	if carrier == "water" then return "ship" end
	if carrier == "tram" then return (power <= 0 or kind:find("unpowered", 1, true)) and "tram_unpowered" or "tram" end
	if carrier == "road" then return kind == "bus" and "bus" or "truck" end
	if carrier == "rail" then
		if power <= 0 or kind:find("unpowered", 1, true) then return "rail_unpowered" end
		return kind == "locomotive" and "locomotive" or "railcar"
	end
	return nil
end

-- class id, estimated flag, reason (Japanese) of an inventory row
function M.classify(row)
	local kind = M.kindOf(row)
	local name = baseName(row.file)
	local drive = row.drive or ""
	local year = num(row.yearFrom)
	if kind == "rail_unpowered" or kind == "tram_unpowered" then
		-- power 0 is a fact of the model, not a guess
		return "unpowered", false, "出力0（動力なし）"
	end
	local named = NAMED[name]
	if kind == "plane" or kind == "helicopter" then
		if named then return named, true, "機種名から推定" end
		-- by year where the name is unknown (other mods' aircraft too, as
		-- ships): every unnamed vanilla aircraft is from 1962 on, so these
		-- cuts change none of them
		if kind == "helicopter" then
			if year > 0 and year < 1955 then return "prop_piston", true, "1955年より前のヘリはピストン（推定）" end
			return "gas_turbine", true, "1955年以降のヘリはタービン（推定）"
		end
		if year > 0 and year < 1950 then return "prop_piston", true, "1950年より前の飛行機はプロペラ（推定）" end
		if year > 0 and year < 1970 then return "jet_early", true, "1950〜1969年の飛行機は初期ジェット（推定）" end
		return "jet_late", true, "1970年以降のジェット旅客機は高バイパス（推定）"
	end
	if kind == "ship" then
		if named then return named, true, "船名から推定" end
		if year <= 1925 then return "ship_steam", true, "1925年以前の船は蒸気（推定）" end
		return "ship_diesel", true, "1926年以降の船はディーゼル（推定）"
	end
	if drive == "STEAM" then return "steam", false end
	if drive == "HORSE" then return "horse", false end
	if drive == "ELECTRIC" then
		if kind == "bus" or kind == "truck" then return "battery", false, "道路の電気車両は電池式" end
		return "electric", false
	end
	if drive == "DIESEL" or drive == "GASOLINE" or drive == "PETROL" then return "combustion", false end
	-- powered land vehicle without a drive field: guess by year
	if year < 1925 then return "steam", true, "動力の種類が空、年から蒸気と推定" end
	return "combustion", true, "動力の種類が空、年から内燃機関と推定"
end

-- The linear part: 1 at YEAR_AXIS[1], 1 - YEAR_DROP[metric] at
-- YEAR_AXIS[2], the same for every class (see YEAR_AXIS)
function M.linearYearFactor(year, metric)
	local y0, y1 = M.YEAR_AXIS[1], M.YEAR_AXIS[2]
	local t = (num(year) - y0) / (y1 - y0)
	if t < 0 then t = 0 elseif t > 1 then t = 1 end
	return 1 - M.YEAR_DROP[metric] * t
end

-- the step rules (M.STEPS) that apply to a class, kind and metric
function M.stepRules(classId, kind, metric)
	local out = {}
	for _, r in ipairs(M.STEPS) do
		if r.metric == metric and r.classes[classId] and (r.kinds == nil or r.kinds[kind]) then out[#out + 1] = r end
	end
	return out
end

-- The year factor of a class (and kind: the steps of M.STEPS may depend on
-- it; nil = no kind-bound step) for metric in region (nil: the default):
-- the linear part times the steps reached, or the steps alone where a rule
-- replaces the linear part.
function M.yearFactor(classId, year, metric, kind, region)
	local f = M.linearYearFactor(year, metric)
	for _, r in ipairs(M.stepRules(classId, kind, metric)) do
		if r.replace then f = 1 end
	end
	for _, r in ipairs(M.stepRules(classId, kind, metric)) do f = f * M.stepFactor(r, year, region) end
	return f
end

-- the locomotive power factor (M.LOCO_POWER) of a power in kW; 1 without one
function M.locoPowerFactor(kind, power)
	if kind ~= "locomotive" then return 1 end
	local p = num(power)
	if p <= 0 then return 1 end
	local r = M.LOCO_POWER
	local x = p / r.ref
	if x < r.clamp[1] then return r.clamp[1] elseif x > r.clamp[2] then return r.clamp[2] end
	return x
end

local function clamp(x, r) if x < r[1] then return r[1] elseif x > r[2] then return r[2] end return x end

function M.speedFactor(kind, vmax)
	local k = M.KIND[kind]
	local v = num(vmax)
	if v <= 0 then return 1 end
	return clamp(v / k.vref, M.SPEED_FACTOR_CLAMP)
end

function M.sizeFactor(kind, row)
	local s = M.SIZE[kind]
	if not s then return 1 end
	local v = num(row[s.field])
	if v <= 0 then return 1 end
	return clamp(math.sqrt(v / s.ref), s.clamp)
end

-- The model's own noise (D-20261129-09 addendum): the rules above give
-- every model of a drive and year the same noise (top speed apart), so a
-- small old tram could be louder than a big one the purchase window calls
-- loud. Vanilla's noise score (metadata.emissions.noise.score, 0-100) knows
-- the models apart, but it grows with the era by itself (an electric tram's
-- median about 11.5 in 1900, 77.5 in 2020) and ignores the drive, so it is
-- used only within an era and a drive: the model's score divided by the
-- median score of its kind and drive at its year (the table's noiseRef),
-- clamped, multiplies all three noise terms. The drive and the era stay
-- with the base values and the year factor.
--   kinds    the kinds that get it, each with the one drive that gets it and
--            whose scores make the median (the most common drive of the
--            kind; another drive of the kind has too few models for a
--            median, and mixing drives would count the drive twice).
--            Locomotives have the power factor, multiple units' scores
--            differ little (raw ratio quartiles 0.96-1.12), trailers, ships
--            and aircraft are left out: 1 for them. Trucks too
--            (D-20261129-09 spec 8.2): the same body with other loads
--            splits the scores, so their medians do not follow the years
--   clamp    the ratio's range; a model introduced after noiseRef's last
--            decade gets at most 1 (spec 8.3: there the growth of the
--            scores is unknown, so a new model would lean loud, against
--            "newer combustion is quieter")
--   window   noiseRef's median at a decade takes the models introduced
--            within this many years of it
--   minCount a decade with fewer models is left out of noiseRef
--   decades  the decades noiseRef is made for (first, last, step)
-- The same for other mods' models (their score read from the model; for
-- -1 the score back from vanilla's values, scoreFromValues; 1 without
-- either). All values provisional.
M.MODEL_NOISE = {
	kinds = { tram = "electric", bus = "combustion" },
	clamp = { 0.67, 1.5 },
	window = 15,
	minCount = 3,
	decades = { 1900, 2030, 10 },
}

local function median(list)
	local s = {}
	for i, v in ipairs(list) do s[i] = v end
	table.sort(s)
	local n = #s
	if n == 0 then return nil end
	if n % 2 == 1 then return s[(n + 1) / 2] end
	return (s[n / 2] + s[n / 2 + 1]) / 2
end
M.median = median

-- noiseRef from samples { { kind =, class =, year =, score = }, ... }:
-- { [kind] = { [decade] = median score } } for the kinds of MODEL_NOISE,
-- only samples of the kind's drive with a score above 0 (the builder hands
-- the inventory's vanilla and official mod models; the DLC is left out,
-- D-20261125-09). A kind without any decade is left out; values not rounded.
function M.noiseRefOf(samples)
	local N = M.MODEL_NOISE
	local out = {}
	for kind, cls in pairs(N.kinds) do
		local t
		for d = N.decades[1], N.decades[2], N.decades[3] do
			local s = {}
			for _, x in ipairs(type(samples) == "table" and samples or {}) do
				local sc, y = tonumber(x.score), tonumber(x.year)
				if x.kind == kind and x.class == cls and sc and sc > 0 and y and math.abs(y - d) <= N.window then s[#s + 1] = sc end
			end
			if #s >= N.minCount then
				t = t or {}
				t[d] = median(s)
			end
		end
		out[kind] = t
	end
	return out
end

-- the median score of kind at year in noiseRef: straight between its
-- decades, the first one's before it, the last one's after it; nil when
-- noiseRef has none for kind. Second result: true when year is after the
-- last decade
function M.noiseRefAt(ref, kind, year)
	local t = type(ref) == "table" and ref[kind] or nil
	if type(t) ~= "table" then return nil end
	local ds = {}
	for d, v in pairs(t) do
		if type(d) == "number" and type(v) == "number" then ds[#ds + 1] = d end
	end
	if #ds == 0 then return nil end
	table.sort(ds)
	local y = num(year)
	if y <= ds[1] then return t[ds[1]] end
	if y >= ds[#ds] then return t[ds[#ds]], y > ds[#ds] end
	for i = 1, #ds - 1 do
		local a, b = ds[i], ds[i + 1]
		if y <= b then return t[a] + (t[b] - t[a]) * (y - a) / (b - a) end
	end
	return t[ds[#ds]]
end

-- The noise ratio of a model (MODEL_NOISE): 1 for a kind or drive that does
-- not get it, without a score above 0 (a model that states none, or -1 for
-- "estimate it") or without noiseRef for the kind; at most 1 after
-- noiseRef's last decade
function M.noiseRatio(kind, classId, score, year, ref)
	local want = M.MODEL_NOISE.kinds[kind]
	if not want or want ~= classId then return 1 end
	local s = tonumber(score)
	if not s or s ~= s or s <= 0 then return 1 end
	local m, beyond = M.noiseRefAt(ref, kind, year)
	if not m or m ~= m or m <= 0 then return 1 end
	local r = clamp(s / m, M.MODEL_NOISE.clamp)
	if beyond and r > 1 then r = 1 end
	return r
end

-- Vanilla's noise ranges by carrier (base model_metadata_util.lua
-- mapAndSplitTransportVehicleEmission): base maps a score of 0-100 onto
-- min..max and splits it into idle / speed / power, so the three add up to
-- the mapped score.
M.VANILLA_NOISE_RANGE = {
	road = { 0, 120 }, tram = { 0, 120 }, rail = { 0, 240 }, water = { 0, 150 }, air = { 500, 2000 },
}

-- The score back from a model's noise values as vanilla made them
-- (D-20261129-09 spec 8.1: a model with score -1, which base fills from its
-- estimate): (idle + speed + power - min) / (max - min) x 100; nil without
-- the three numbers or a range for carrier
function M.scoreFromValues(carrier, t)
	local r = M.VANILLA_NOISE_RANGE[carrier]
	if not r or type(t) ~= "table" then return nil end
	local sum = 0
	for _, c in ipairs({ "idle", "speed", "power" }) do
		local v = tonumber(t[c])
		if not v or v ~= v then return nil end
		sum = sum + v
	end
	return (sum - r[1]) / (r[2] - r[1]) * 100
end

-- PCC cars (D-20261130-10): vanilla's data has no "PCC" flag, so a model is
-- one when its English name, its name or its file's base name has "pcc" as
-- a word (any case; letters and digits around it make it part of another
-- word, "_" separates: pcc_1643_pittsburgh, pcc_a_7_v2), or by base name the
-- Tatra T4 (a descendant of Tatra's licensed PCC design, T1 / T3) and its
-- four freight bodies.
-- By base name like NAMED, so another mod's tatra_t4.mdl is one as well.
-- For other mods' models (apply.lua) the name is the one the game resolved
-- in the player's language, and a translation may drop "PCC" (vanilla's
-- Japanese Pittsburgh has none), so the file name is the reliable sign
-- there; the table's own models do not take that path.
local PCC_NAMED = { tatra_t4 = true, tatra_t4_bulk = true, tatra_t4_stake = true, tatra_t4_tank = true, tatra_t4_box = true }
M.PCC_NAMED = PCC_NAMED
local function hasPccWord(s)
	return type(s) == "string" and s:lower():find("%f[%w]pcc%f[%W]") ~= nil
end
function M.isPcc(row)
	local name = baseName(row.file)
	return PCC_NAMED[name] == true or hasPccWord(row.name_en) or hasPccWord(row.name) or hasPccWord(name)
end

-- Hand exceptions: multipliers on the formula's result, with the reason.
-- match(row, classId, kind) -> true; mult = { pollution = {idle=,speed=,power=} | number, noise = ... }
M.EXCEPTIONS = {
	{
		id = "steam_tram",
		match = function(row, cls, kind) return cls == "steam" and kind == "tram" end,
		mult = { pollution = 0.7, noise = 0.8 },
		why = "路面の蒸気機関は街中を走るため、覆いと復水器で煙と音を抑えていた（蒸気トラムの規制）",
	},
	{
		-- the first electric noise step is 1970, so without this a tram of
		-- 1945-1965 was no quieter than one of 1920 and gave no reason to
		-- replace it; x0.75 is provisional (D-20261130-10), pollution as is
		id = "pcc",
		match = function(row, cls, kind) return cls == "electric" and kind == "tram" and M.isPcc(row) end,
		mult = { noise = 0.75 },
		why = "PCC カーは静かさをねらって設計された量産のトラム（弾性車輪・防振の台車・滑らかな加減速）。タトラ T4 は PCC の技術を受け継ぐ車両",
	},
	{
		id = "freight_wagon_cast_iron",
		match = function(row, cls, kind)
			return kind == "rail_unpowered" and num(row.capacity_cargo) > 0 and num(row.yearFrom) < 2000
		end,
		-- x4.6 puts a wagon at 80 km/h level with an electric locomotive of
		-- the same year at the reference power before 1970 (electric noise
		-- has no linear drop, so 1969 is the closest year) and up to about
		-- 2 dB above it once electric noise steps down (the reality check:
		-- old wagons +7-9 dB in reality, the draft's x1.5 left them 3 dB
		-- below; D-20261116-58 (4): "the same or a little above")
		mult = { noise = { idle = 1, speed = 4.6, power = 1 } },
		why = "2000年より前の貨車は鋳鉄の制輪子で車輪が荒れ、転がり音が大きい（欧州は2010年代に複合材へ交換）。80 km/h で同じ年の電気機関車と同じか少し上（0〜約 +2 dB）に",
	},
}

-- Dust of open bulk loads (D-20261116-76, -78; provisional, "to be tuned
-- later"): coal, ore, sand or stone in an open wagon or a dump truck blow
-- dust while the vehicle stands (loading, waiting at a signal) as much as
-- when it runs, empty or full (the residue stays in the box). So it is an
-- additive idle term (the engine emits idle standing still and running
-- alike, probe G1), not a multiplier: the unpowered class has idle 0, which
-- no EXCEPTIONS factor can lift. Vanilla gave every wagon pollution score
-- 5, idle 1.625 (base model_metadata_util.lua); the unpowered class took
-- that away, and this gives the open bulk wagons back about as much.
--   base   raw pollution idle per wagon or truck (before the table's scale,
--          like the class values): about 1/8 of a combustion truck at
--          cruise (raw idle 7 + speed 3 + part of power 9.5, times its
--          year factor: about 8 to 10 before 1990)
--   kinds  who gets it: unpowered rail and tram cars and trucks (the
--          load decides, apply.lua dustWeight); a powered car (a bulk
--          tram, a freight railcar) does not (D-20261116-78: the trailed
--          vehicles; a truck stands for the trailer it carries)
--   steps  by the vehicle's yearFrom: covered wagons, tarpaulins and water
--          spraying came with the dust rules of the 1990s (US EPA PM10
--          standard 1987, EU air quality directives of the 1990s), so 1
--          until 1989, 0.6 in the 1990s, 0.3 in the 2000s and nearly
--          nothing from 2010 (sealed hoppers and covered gondolas the
--          rule); the same in every region (no decision on regional dates)
--   light  grain and cement: grain is not mineral dust and cement went
--          into sealed hoppers early, so a vehicle that carries only those
--          gets this share
-- Which loads are bulk is read from the model's cargo sets
-- (apply.lua dustWeight): the class BULK, or only bulk cargo types; a set
-- with UNIVERSAL (a closed van) or only other classes (FLATBED, LIQUID,
-- GOODS) is not dusty.
M.DUST = {
	base = 1,
	kinds = { rail_unpowered = true, tram_unpowered = true, truck = true },
	steps = { { from = 1990, f = 0.6 }, { from = 2000, f = 0.3 }, { from = 2010, f = 0.05 } },
	light = 0.5,
	-- vanilla's bulk cargo types (cargoClasses with BULK, base/content/cargos)
	bulkTypes = { coal = true, iron_ore = true, stone = true, sand = true, clay = true, sawdust = true,
		fertilizer = true, grain = true, cement = true },
	lightTypes = { grain = true, cement = true },
	-- the decade introductions (era_and_region texts.lua M.emission.dust)
	group = "dust",
}

-- the year factor of the dust (1 before its first step)
function M.dustYearFactor(year)
	return M.stepFactor(M.DUST, num(year))
end

-- Raw pollution idle a vehicle of kind and year adds for its bulk load;
-- weight 1 = dusty bulk, M.DUST.light = grain or cement only, 0 or nil =
-- none. 0 for every other kind.
function M.dustIdle(kind, year, weight)
	local w = tonumber(weight) or 0
	if w <= 0 or not M.DUST.kinds[kind] then return 0 end
	return round3(M.DUST.base * w * M.dustYearFactor(year))
end

local COMPONENTS = { "idle", "speed", "power" }
M.COMPONENTS = COMPONENTS
local METRICS = { "pollution", "noise" }
M.METRICS = METRICS

local function round(x) return math.floor(x * 1000 + 0.5) / 1000 end

-- Values of one inventory row in region (nil: the default region), with
-- noiseRef (M.noiseRefOf; nil: no model noise ratio, 1) and the model's
-- noise score in row.noise_score_final (the inventory's column):
-- { class, kind, estimated, estimateWhy, factors = {...}, pollution = {...}, noise = {...}, exceptions = { ids } }
function M.compute(row, region, noiseRef)
	local kind = M.kindOf(row)
	if not kind then return nil end
	local cls, est, estWhy = M.classify(row)
	local c = M.CLASS[cls]
	local k = M.KIND[kind]
	local sf = M.speedFactor(kind, row.topSpeed_kmh)
	local zf = M.sizeFactor(kind, row)
	local lf = M.locoPowerFactor(kind, row.power_kW)
	local nf = M.noiseRatio(kind, cls, row.noise_score_final, row.yearFrom, noiseRef)
	local r = { class = cls, kind = kind, estimated = est and true or false, estimateWhy = estWhy, exceptions = {}, exceptionWhy = {},
		factors = { speed = sf, size = zf, locoPower = lf, modelNoise = nf } }
	for _, m in ipairs(METRICS) do
		local yf = M.yearFactor(cls, row.yearFrom, m, kind, region)
		r.factors["year_" .. m] = yf
		r[m] = {}
		for _, comp in ipairs(COMPONENTS) do
			local v = c[m][comp] * k[m] * yf * zf
			if m == "noise" then v = v * nf end
			if comp == "speed" then v = v * sf end
			if comp == "power" then v = v * lf end
			r[m][comp] = v
		end
	end
	for _, e in ipairs(M.EXCEPTIONS) do
		if e.match(row, cls, kind) then
			r.exceptions[#r.exceptions + 1] = e.id
			r.exceptionWhy[#r.exceptionWhy + 1] = e.why
			for _, m in ipairs(METRICS) do
				local mu = e.mult[m]
				if mu then
					for _, comp in ipairs(COMPONENTS) do
						r[m][comp] = r[m][comp] * (type(mu) == "table" and (mu[comp] or 1) or mu)
					end
				end
			end
		end
	end
	for _, m in ipairs(METRICS) do
		for _, comp in ipairs(COMPONENTS) do r[m][comp] = round(r[m][comp]) end
	end
	return r
end

-- Emission at speed v (km/h) and power share p (0..1), as the engine computes it.
function M.emissionAt(t, vmax, v, p)
	vmax = num(vmax)
	local ratio = vmax > 0 and math.min(v, vmax) / vmax or 0
	return t.idle + t.speed * ratio + t.power * p
end

-- City operating point used for the "lowest in town" table: 40 km/h (or the
-- vehicle's top speed if lower) and 30 % power on average (stop-and-go).
M.CITY = { speed = 40, power = 0.3 }

-- Key the mod would match: the model path from "vehicle/" on, with a zip
-- archive name folded into its folder (base ships models in zips:
-- vehicle/train/x.zip:x/x.mdl is ::/vehicle/train/x/x.mdl in the game),
-- and the mod's id in front for a mod's model ("ug_tgv_pse::vehicle/...").
-- The id is the game's prefix of the file name ("<modId>::/vehicle/...",
-- base's "::/" has none) or modId (the inventory's source of an official
-- mod's row; "base" or nil: none). With the path alone, another mod that
-- ships a model under an official mod's path got the official values
-- (review 2026-11-16).
function M.modelKey(file, modId)
	local f = tostring(file):gsub("[^/]+%.zip:", "")
	local id = modId
	if id == nil then id = f:match("^([^:/]+)::") end
	if id == "base" then id = nil end
	local path = f:match("(vehicle/.+%.mdl)$") or f
	if id and id ~= "" then return id .. "::" .. path end
	return path
end

-- vehicles: { i, kind, pax, vmax, yearFrom, yearTo, city = { ours|vanilla = { pollution, noise } } }
-- Lowest-emitting city vehicle per decade (passenger trams and buses).
-- "kept" = every model introduced so far (old vehicles can run forever),
-- "buy" = models on sale that year.
function M.cityBest(vehicles)
	local out = {}
	for y = 1850, 2030, 10 do
		local row = { year = y }
		for _, mode in ipairs({ "kept", "buy" }) do
			row[mode] = {}
			for _, src in ipairs({ "ours", "vanilla" }) do
				row[mode][src] = {}
				for _, m in ipairs(M.METRICS) do
					local best, bestSeat, bestWork
					for _, v in ipairs(vehicles) do
						local ok = (v.kind == "tram" or v.kind == "bus") and v.pax > 0 and v.yearFrom <= y
						if ok and mode == "buy" and v.yearTo > 0 and v.yearTo < y then ok = false end
						if ok then
							local e = v.city[src][m]
							local seat = e / v.pax * 100
							if not best or e < best.value then best = { i = v.i, value = e } end
							if not bestSeat or seat < bestSeat.value then bestSeat = { i = v.i, value = seat } end
							-- the grid sums what is on it now, so a slower vehicle stays longer
							-- per trip: per transport work = per 100 seats / speed (x40 km/h)
							local work = seat * M.CITY.speed / math.min(v.vmax, M.CITY.speed)
							if not bestWork or work < bestWork.value then bestWork = { i = v.i, value = work } end
						end
					end
					row[mode][src][m] = { vehicle = best, seat = bestSeat, work = bestWork }
				end
			end
		end
		out[#out + 1] = row
	end
	return out
end

return M
