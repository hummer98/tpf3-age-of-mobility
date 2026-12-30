-- Writes mod.json and strings.json from the features' params, so no two
-- people edit the same block of mod.json: a feature declares its settings
-- in its own file and this rebuilds the rest. Also the mod's name and
-- description for the game's mod list (_metadata/modinfo.json, and
-- mod_name / mod_desc in strings.json) from M.META and the index. Also writes the build id
-- (content/core/build.lua and the BUILD line of content/mod.script.lua):
-- a hash of every content Lua file, so a game still holding an older
-- feature or index after an update is caught without anyone bumping a
-- number by hand. And mod.json's revision, from the version in
-- content/core/version.lua (see M.revisionOf); --check also stops when
-- CHANGELOG.md's newest release is not that version.
-- strings.json carries every TF3 language (core/l10n.lua LANGS): en and ja
-- from the features, the others from their translation files
-- (content/translations/<code>.lua, tools/locale.lua), the English where a
-- translation is missing or stale.
--   luajit tools/generate.lua          write the files
--   luajit tools/generate.lua --check  exit 1 when one is out of date
--   luajit tools/generate.lua --stale [--json DIR] [lang ...]
--                                      list per language the missing and
--                                      stale translations (all languages
--                                      but ja / en when none is named);
--                                      --json: one DIR/<lang>.json each, the
--                                      texts to translate (key, src, en, ja)
-- Also a module (tests): returns M when loaded with dofile.
local M = {}

-- run as a script: arg[0] ends in tools/generate.lua. The loader goes in
-- first: the string prefix below comes from the core's registry.
-- (run from inside tools/ too: arg[0] is then just generate.lua)
local here = arg and arg[0] and (arg[0]:match("^(.-)/?tools/generate%.lua$") or (arg[0]:match("^%./?generate%.lua$") and "..")
	or (arg[0] == "generate.lua" and ".."))
local root = here and (here == "" and "." or here)
if root then dofile(root .. "/tools/env.lua")(root) end

-- The mod as a whole: name, summary and description for the game's mod
-- list. The game lists a local mod by _metadata/modinfo.json (without it,
-- by its folder name) and does not translate that file through the mod's
-- strings.json, and mod.io keeps one text for all languages; so modinfo.json
-- carries both languages in one text (the summary "English / 日本語", the
-- description a section per language), as the published Cursor Altitude
-- Tooltip does. The name alone is English only, in every language (the rule
-- for published mods' titles: Japanese goes in the summary and the
-- description, not the title; mod.io allows 50 characters): modinfo.json's
-- name and strings.json's mod_name are both M.META.<lang>.name, the same
-- English text. ja.title is the Japanese section's heading in the description.
-- The feature list in the description is built from the index: each
-- feature's own name, plus its line from M.META.features when there is one
-- (without one it is listed by its name only; a test asks for the line and
-- the row in docs/modio_description.md, but for the exceptions it names).
M.META = {
	modId = "hummer_age_of_mobility",
	author = "hummer",
	-- to be confirmed before publishing
	license = "MIT",
	tags = { "Script Mod" },
	url = "",
	ja = {
		-- English only, as en.name (published titles are English only)
		name = "Age of Mobility Rework",
		title = "モビリティの時代",
		summary = "「早く運ぶこと」の意味を取り戻す大型改修。1900〜2030年代の交通・町・公害を作り直します。",
		intro = "Transport Fever 3 に、「早く運ぶこと」の意味を取り戻す大型改修 MOD です。1900年から2030年代までの、交通・町・公害のルールを作り直しています。数値はテストプレイで調整を続けており、版によって変わることがあります。",
		pillars = {
			"速達性と特急料金：ほかの町から公共交通で来た住民の移動の速さを、時代ごとの期待速度と比べます。期待速度より速いほど、着いた町の経験値が増えます。速い鉄道の路線は「急行」「特急」に認定され、運賃に割増が付きます。肉や魚などの生鮮貨物も、早く届けるほど運賃と町の経験値が増えます。",
			"産業の公害対策：産業ごとに公害対策を付けられます。対策は、決まった貨物を届け続けている間だけ効きます。住民の公害の感度は、1900年には現代の4分の1で、時代とともに上がります。バニラの「産業の緑化」と清掃工場は使えなくなります。",
			"車両の公害と経年劣化：車両の公害と騒音は、駆動方式と年式で決まります。陸の車両では、公害は蒸気がいちばん多く、電気ではほとんど出ません。耐用年数を過ぎた車両は、運行費が年ごとに増え続けます。",
			"文化圏と時代紹介：マップは欧州・北米・日本のどれかの文化圏になり、期待速度や公害の感度が上がる時期が変わります。10年ごとに、その文化圏の交通と公害の出来事をポップアップで紹介します。BGM は、どの文化圏でも、その時代に流行った様式の曲に切り替わります。",
			"物価と人件費：運賃も費用も物価に合わせて上がり、人件費は物価より速く上がります。車両1台ごとに、乗務員の固定費が毎月かかります。史実と同じように、時代が進むほど人件費の負担が重くなり、利用の少ない小さな路線は維持が難しくなっていきます。",
			"産業の増産と誘致：加工の産業は貨物を、鉱山や農場などの原料の産業は労働者と食料を届けると、増産できます。要らない産業を閉鎖したり、新しい産業を町の外れに誘致したりもできます。",
			"船とコンテナヤード：貨物船とタンカーの積載量を、その時代の実際の船に合わせました。大きい船ほど、運ぶ量あたりの運行費は安く、港での積み下ろしには時間がかかります。1966年からは、港にコンテナヤードを建てると、本や工具などの商品貨物を大型船に速く積み下ろしできます。",
			"新しい産業の解禁：レベルの高い町が増えると、新しい貨物が1つずつ解禁され、その産業が地図に現れます。町の需要は、Lv12 以降も増え続けます。",
			"ルールの説明と今のゲームでの値は、左上の AoM ボタンのウィンドウで見られます。",
		},
		featuresHeading = "機能：設定で1つずつオン／オフできます。開発用のものを除き、初期値はオンです。",
		-- the features off by default (the development settings: test
		-- tools, processing time meter), left out of the list above: {1} =
		-- their names, in index order
		offNote = "設定の「{1}」は開発用です。ふだんのプレイではオフのままにしてください。",
		recommendedHeading = "併用をおすすめする MOD",
		recommended = {
			"Public Roads（mod.io 6460963）：車だけの道路は無料、バス・トラムの道路と線路は有料になります。一般道は公共のもの、公共交通の設備は事業者の負担、という考え方がこの MOD と合います。",
			"Speed Limit Tool（mod.io 6432974）：道路や線路の区間ごとに制限速度を変えられます。",
			"Industry Pollution Display（mod.io 6536959）：産業・車庫・メンテナンス設備のウィンドウに、公害と騒音を数字で出します。公害対策や低公害型の設備で、どれだけ減ったかが分かります。",
		},
		notesHeading = "注意",
		notes = {
			"新しいゲームで始めてください。途中での導入はおすすめしません。",
			"経済や産業を大きく変えるほかの MOD との併用は、想定していません。",
			"不具合の報告には、ゲームのログ stdout.txt の [AgeOfMobility] で始まる行を添えてください。",
			"文はゲームの 13 言語すべてにあります。作者は日本語で書き、ほかの言語は日本語から AI で訳しています。",
		},
		licenseLine = "ライセンス：{1}",
	},
	en = {
		name = "Age of Mobility Rework",
		title = "Age of Mobility Rework",
		summary = "Makes speed matter again: transport, towns and pollution reworked from 1900 to the 2030s.",
		intro = "A large rework that makes speed matter again in Transport Fever 3. It redoes the rules for transport, towns and pollution from 1900 to the 2030s. The numbers are tuned through test play and may change between versions.",
		pillars = {
			"Trip speed and express fares: The travel speed of residents arriving by public transport from another town is compared with the expected speed of the era. The more they beat it, the more experience their destination town gains. Fast railway lines are rated \"express\" or \"limited express\" and earn a surcharge on their fares. Fresh cargo such as meat and fish also earns higher fares and more town experience the sooner it is delivered.",
			"Pollution control for industries: Pollution control can be fitted to each industry. It works only while you keep delivering the cargo it needs. In 1900 residents' pollution sensitivity is a quarter of the modern level, and it rises with the era. Vanilla's \"industry greenify\" and cleaning plant are no longer available.",
			"Vehicle pollution and ageing: A vehicle's pollution and noise depend on its type of drive and the year it was introduced. Among land vehicles, steam pollutes the most, and electric vehicles hardly at all. Once a vehicle is past its lifespan, its running cost keeps rising every year.",
			"Cultural regions and era introductions: Each map belongs to one of three cultural regions: Europe, North America or Japan. The region decides when the expected speed and the pollution sensitivity rise. Every ten years a pop-up introduces an event from that region's history of transport and pollution. In every region, the music changes to styles popular in that era.",
			"Prices and wages: Fares and costs both rise with prices, and wages rise faster than prices. Every vehicle also pays a fixed crew cost each month. As in history, wages become a heavier burden as the years go by, and small, little-used lines become harder to keep running.",
			"Boosting and attracting industries: Deliver cargo to a processing industry, or workers and food to a raw industry such as a mine or a farm, to boost its output. You can also close industries you don't need and attract new ones to the edge of a town.",
			"Ships and container yards: Cargo ships and tankers have the capacity of real ships of their era. The bigger the ship, the less it costs to run per unit carried, and the longer it takes to load and unload in port. From 1966, large ships load and unload goods cargo such as books and tools faster at a container yard built in a port.",
			"Unlocking new industries: As more towns reach higher levels, new cargo is unlocked one type at a time, and its industries appear on the map. Towns' demands keep growing past level 11.",
			"The rules and this game's current values are in the window behind the AoM button at the top left.",
		},
		featuresHeading = "Features: each can be switched on or off in the mod settings. All are on by default, except the development settings.",
		offNote = 'The settings "{1}" are for development. Leave them off for normal play.',
		recommendedHeading = "Recommended with",
		recommended = {
			"Public Roads (mod.io 6460963): Car-only roads are free, while bus and tram roads and tracks cost money. Public roads belong to everyone and transit infrastructure to the operator, which fits this mod.",
			"Speed Limit Tool (mod.io 6432974): Sets speed limits per road or track section.",
			"Industry Pollution Display (mod.io 6536959): Shows pollution and noise as numbers in the windows of industries, depots and maintenance buildings, so you can see how much pollution control and clean buildings have cut them.",
		},
		notesHeading = "Notes",
		notes = {
			"Start a new game with this mod. Adding it to a game in progress is not recommended.",
			"It is not meant to be used together with other mods that greatly change the economy or industries.",
			"When reporting a problem, include the lines starting with [AgeOfMobility] from the game log, stdout.txt.",
			"Texts are in all 13 languages of the game: the author writes in Japanese, and the other languages are AI translations from it.",
		},
		licenseLine = "License: {1}",
	},
	-- one text per feature id, after its name in the feature list; the same
	-- text as its table row in docs/modio_description.md (a test compares)
	features = {
		industry_auto_extend_off = { ja = "産業が自動で拡張する速さを、バニラと同じ・ゆっくり・とてもゆっくり・止める から選べます。", en = "Choose how fast industries extend on their own: same as vanilla, slow, very slow or stop." },
		cleaning_plant_off = { ja = "範囲内の公害を出どころによらず消すバニラの清掃工場を、建設メニューから外します。すでに建てたものは、そのまま動きます。", en = "Removes vanilla's cleaning plant from the build menu. The plant clears all pollution in range, whatever the source. Cleaning plants already built keep working." },
		greenify_off = { ja = "許可1つで産業の公害をずっと9割減らせる、会社ランクの報酬を外します。", en = "Removes the company rank reward that cuts an industry's pollution by 90% for good with a single permit." },
		city_flat_fare = { ja = "最低距離までの短い乗車は一律の運賃、それより長い乗車はバニラと同じ距離比例の運賃です。", en = "Rides up to the minimum distance pay a flat fare; longer rides pay by distance as in vanilla." },
		cargo_base_fare = { ja = "貨物の運賃に、1個ごとの基本料金を追加します。1個あたりの収入が増えるので、短い距離の輸送でも割に合いやすくなります。", en = "Adds a base charge per item to cargo fares. Each item earns more, so short hauls pay off more easily." },
		rank_fare_off = { ja = "会社ランクが上がっても、運賃が下がらなくなります。", en = "Fares no longer fall as your company rank rises." },
		late_level_demands = { ja = "Lv12 以降も、町の欲しがる貨物が2レベルごとに1種ずつ増えます。", en = "Past level 11, towns ask for one more type of cargo every 2 levels." },
		era_and_region = { ja = "欧州・北米・日本から文化圏を決め、10年ごとに時代を紹介します。", en = "Sets the cultural region to Europe, North America or Japan, and introduces the era every ten years." },
		exposure_pollution_rating = { ja = "住民の公害の感度が、1900年の低い水準から時代とともに上がります。欧州は2010年代、北米・日本は2000年代に、バニラと同じ水準に届きます。", en = "Residents' pollution sensitivity rises with the era from a low level in 1900. It reaches vanilla's level in the 2010s in Europe and in the 2000s in North America and Japan." },
		passenger_speed_xp = { ja = "ほかの町からの公共交通での速さが時代の期待を上回る町ほど、町の経験値が増えます。最大で1.5倍です。", en = "The more public transport from other towns beats the era's expected speed, the more town experience a town gains, up to 1.5 times." },
		price_index = { ja = "物価と人件費が年とともに上がり、運賃と貨物の収入、建設費、維持費、車両の価格と運行費に効きます。車両1台ごとに、乗務員の固定費も毎月かかります。銀行の融資の額も物価とともに上がり、収入の多い会社ではさらに増えます。上がる速さは、ゲームプレイ設定の「インフレ」で選べます。", en = "Prices and wages rise over the years and affect fares, freight income, construction costs, upkeep, vehicle prices and running costs. Every vehicle also pays a fixed crew cost each month. The bank's loan offers rise with prices too, and further for a company with a large income. The gameplay setting \"Inflation\" sets how fast prices and wages rise." },
		emission_factors = { ja = "産業の公害と騒音が、緑化ではなく、産業ごとに付けた公害対策で下がるようになります。", en = "Industries' pollution and noise are lowered by the pollution control fitted to each industry, not by greenify." },
		trade_record = { ja = "産業ごとの出荷の評価を、毎月記録します。記録するだけで、ゲームの動きは変えません。", en = "Records each industry's shipping rating every month. It only keeps the record and changes nothing in the game." },
		industry_closure = { ja = "産業ウィンドウから産業を閉鎖でき、建設メニューのパークから、町を選んで産業を誘致できます。どちらも費用がかかります。誘致した産業は、30〜45 日ほどで町の外れに建ちます。次の誘致は、5年待つか、誘致した産業から十分な量を運び出すとできるようになります。", en = "Close an industry from its window, or attract one from \"Perks\" in the build menu by choosing a town. Both cost money. An attracted industry is built at the edge of the town in about 30 to 45 days. You can attract the next one after 5 years, or sooner by shipping enough from the last one." },
		industry_upgrades = { ja = "産業ウィンドウから、公害対策・増産・在庫の増強を付けられます。どれも、設置費と毎月の維持費がかかります。公害対策と増産は、決まった貨物を届け続けている間だけ効きます。原料の産業の増産には、路線で運んだ労働者と食料が要ります。公害対策と増産は、時代が進むほど上のレベルを付けられます。", en = "Fit pollution control, an output boost or bigger storage from the industry window. Each has a fitting cost and a monthly upkeep. Pollution control and the boost work only while you keep delivering the cargo they need. A raw industry's boost needs food and workers brought by your lines. Higher levels of pollution control and the boost become available as the years go by." },
		clean_maintenance = { ja = "1970年から、道路・鉄道・船のメンテナンス設備に、公害と騒音が少なく維持費が高い低公害型が加わります。道路と鉄道の低公害型は、75m四方の敷地の中央に建物があり、周りを森が囲みます。", en = "From 1970, road, rail and water maintenance buildings also come in a clean version with less pollution and noise and higher upkeep. The clean road and rail buildings stand in the middle of a 75 m by 75 m site, surrounded by trees." },
		clean_depot = { ja = "1970年から、バス・トラック・トラム・鉄道・船の車庫に、公害と騒音が少なく維持費が高い低公害型が加わります。", en = "From 1970, bus, truck, tram, rail and water depots also come in a clean version with less pollution and noise and higher upkeep." },
		vehicle_emissions = { ja = "車両の公害と騒音を、駆動方式と年式で決め直します。陸の車両では、蒸気がいちばん汚く、電気がいちばんきれいです。同じ方式なら、新しい車両ほど、運ぶ人数あたりではきれいで静かです。電気のトラムと内燃機関のバスは型ごとにも騒音が違い、PCC 型のトラムは静かです。古い年代のばら積みの貨車とダンプは、止まっていても粉じんを出します。", en = "Vehicles' pollution and noise follow their type of drive and the year they were introduced. Among land vehicles, steam is the dirtiest and electric the cleanest. Among vehicles with the same drive, newer ones are cleaner and quieter per passenger. Electric trams and combustion buses also differ in noise by model, and PCC-type trams are quiet. Older bulk wagons and dump trucks give off dust even when standing still." },
		express_fare = { ja = "走行時の平均速度が時代ごとの基準に届いた鉄道の路線は、「急行」「特急」に認定され、乗客全員の運賃に割増が付きます。1981年からは、150 km/h 以上の路線が「超特急」になり、運賃が2倍になります。", en = "Railway lines whose average running speed reaches the era's thresholds are rated \"express\" or \"limited express\", and all their passengers pay a surcharge. From 1981, lines at 150 km/h or more are rated \"super express\" and earn double fares." },
		vehicle_aging = { ja = "耐用年数を過ぎた車両は、運行費が年ごとに増え続け、公害と騒音も一定のところまで増えます。買い替えれば元に戻ります。", en = "Past their lifespan, vehicles' running costs keep rising every year, and their pollution and noise rise to a fixed limit. Replacing the vehicle resets this." },
		vehicle_lifespans = { ja = "車両の耐用年数を、種類ごとの現実の目安に合わせます。バス・トラックは15年、鉄道は35年、船は30年、飛行機は25年です。", en = "Sets lifespans close to real ones for each kind of vehicle: 15 years for buses and trucks, 35 for rail, 30 for ships and 25 for aircraft." },
		prosperity_xp = { ja = "Lv12 以上の町で、町が求める貨物のうち、安定して届く種類が多いほど、公共交通で旅客が着いたときの町の経験値が増えます。最大で1.5倍です。", en = "In towns of level 12 and up, passengers arriving by public transport bring more town experience the more of the requested cargo types arrive steadily, up to 1.5 times." },
		station_emissions = { ja = "駅・停留所・ターミナルが出す公害を約4分の1、騒音を約半分にします。", en = "Cuts the pollution of stations, stops and terminals to about a quarter and their noise to about half." },
		cargo_freshness = { ja = "肉・飲料・魚・野菜などの生鮮貨物を町に早く届けるほど、運賃と町の経験値が増えます。最大で1.3倍です。", en = "The sooner fresh cargo such as meat, beverages, fish and vegetables reaches a town, the more it earns in fares and town experience, up to 1.3 times." },
		strawberries = { ja = "傷みやすい新しい生鮮貨物「いちご」と、産地の「いちご農園」を追加します。1910年に一番大きい町がいちごを求めるようになり、離れた場所に農園が1つ拓かれます。1個あたりの町の経験値は、野菜の8倍です。", en = "Adds strawberries, a new fresh cargo that spoils quickly, and the strawberry farm that grows them. In 1910 the largest town starts to ask for strawberries, and one farm opens some distance away. Each item brings 8 times the town experience of vegetables." },
		prospecting_off = { ja = "見つかるかどうかが運次第の、バニラの資源調査を外します。原料の産業は「産業の閉鎖と誘致」で誘致できます。", en = "Removes vanilla's prospecting, which may or may not find a resource. Raw industries can be attracted with \"Closing and attracting industries\" instead." },
		industry_spawn_weights = { ja = "人手の要る加工の工場は町の近くに、農場や鉱山などの原料の産業は同じ種類の産業の近くに出やすくなります。", en = "Processing plants that need many workers tend to appear near towns, and raw industries such as farms and mines near others of their kind." },
		era_bgm = { ja = "その時代に流行った様式の BGM を、年代ごとに3曲流します。ジュークボックスで手で選んだプレイリストは残します。", en = "Plays music in the styles popular at the time, three tracks for each decade. A playlist you picked by hand in the jukebox keeps playing." },
		aom_window = { ja = "左上の AoM ボタンで、ルールの説明、これまでの時代紹介、直近12か月の統計、町ごとの旅客の移動時間、会社の最高記録を見られるウィンドウを開きます。会社の路線が初めて急行に認定されたときや、列車が初めて時速100kmに達したときなどには、新聞の号外が開きます。", en = "The AoM button at the top left opens a window with the rules, the era introductions so far, statistics of the last 12 months, passengers' travel times by town and the company's records. A newspaper's extra edition opens at the company's milestones, such as its first express or its first train to reach 100 km/h." },
		industry_unlock = { ja = "町をレベルの高い順に並べた「町のピラミッド」が高くなると、加工の回数の少ない貨物から1つずつ解禁され、その産業が地図に現れます。Lv5 から上の需要には、解禁された貨物だけが入ります。", en = "The \"town pyramid\" ranks towns by level. As it rises, new cargo is unlocked one type at a time, starting with the least processed, and its industries appear on the map. Demands from level 5 up take unlocked cargo only." },
		ship_rework = { ja = "貨物船とタンカーの積載量と、すべての船の運行費を決め直します。大きい船ほど運ぶ量あたり安くなります。1966年から、港にコンテナヤードを建てられます。貨物船のうち3種類は、商品貨物だけを運ぶコンテナ船になります。旅客の小型船を2種類追加します。", en = "Reworks the capacity of cargo ships and tankers and the running costs of all ships. The bigger the ship, the less it costs per unit carried. From 1966 you can build container yards in ports. Three cargo ships become container ships that carry goods cargo only, and two small passenger ships are added." },
		heritage_train = { ja = "長く走った列車には、思い入れのある人がいるようです。", en = "Some trains, it seems, are missed when they go." },
	},
}

local function readFile(path)
	local f = io.open(path, "rb")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return s
end
M.readFile = readFile

-- string keys share one namespace with every other mod's strings.json
-- (registry.lua holds it: the features look their own keys up at runtime)
M.STRING_PREFIX = require("hummer_age_of_mobility::/core/registry.lua").STRING_PREFIX

local function str(s)
	s = tostring(s)
	s = s:gsub('[%c"\\]', function(c)
		if c == '"' then return '\\"' end
		if c == "\\" then return "\\\\" end
		if c == "\n" then return "\\n" end
		if c == "\t" then return "\\t" end
		return string.format("\\u%04x", c:byte())
	end)
	return '"' .. s .. '"'
end
M.str = str

local function list(items)
	local out = {}
	for i, v in ipairs(items) do out[i] = str(v) end
	return "[" .. table.concat(out, ", ") .. "]"
end

-- string keys of one param, shared by mod.json and strings.json
local function keys(paramKey)
	local base = M.STRING_PREFIX .. paramKey
	return base .. "_name", base .. "_tip", function(i) return base .. "_v" .. i end
end

-- { {key, name = {ja,en}, tooltip = {ja,en}|nil, uiType, values = {{ja,en}...}, defaultIndex (0-based)} }
-- made: also the settings a feature still being made (developing) will
-- have, for their texts; without it, the settings the player is offered
function M.params(features, made)
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local out = {}
	for _, f in ipairs(features) do
		-- a hidden feature (registry FIELDS) is not offered: no switch, no
		-- options. What keeps it off is registry.options, whatever the game
		-- hands over and whatever its default
		if f.hidden == true and not (made and f.developing == true) then goto continue end
		out[#out + 1] = {
			key = registry.paramKey(f.id), name = f.name, tooltip = f.description, uiType = "Button",
			values = { { ja = "オフ", en = "Off" }, { ja = "オン", en = "On" } },
			defaultIndex = registry.switchDefault(f) - 1, switch = true,
		}
		for _, p in ipairs(f.params or {}) do
			out[#out + 1] = {
				key = registry.paramKey(f.id, p.key), name = p.name, tooltip = p.tooltip, uiType = p.uiType or "ComboBox",
				values = p.values, defaultIndex = (p.default or 1) - 1,
			}
		end
		::continue::
	end
	return out
end

-- the features' own texts (F.strings) as { key, text = {ja, en} }, in index
-- order and by key within a feature (pairs order differs between runs)
function M.strings(features)
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local out = {}
	for _, f in ipairs(features) do
		local names = {}
		for k in pairs(f.strings or {}) do names[#names + 1] = k end
		table.sort(names)
		for _, k in ipairs(names) do out[#out + 1] = { key = registry.stringKey(f.id, k), text = f.strings[k] } end
	end
	return out
end

-- The mod's description in one language: intro, pillars, the features of
-- the index (name + line), recommended mods, notes, licence. Plain text with
-- single line breaks and no blank line: modinfo.json separates the
-- languages with blank lines.
function M.description(features, lang)
	local t = M.META[lang]
	local L = { t.intro }
	for _, p in ipairs(t.pillars) do L[#L + 1] = "● " .. p end
	L[#L + 1] = t.featuresHeading
	-- the heading says on by default but for the development settings: a
	-- feature off by default (for development) is named in the notes instead
	local off = {}
	for _, f in ipairs(features) do
		local name = f.name and f.name[lang] or f.id
		if f.hidden == true then
			-- not offered: neither listed nor named among the development settings
		elseif f.defaultEnabled == false then
			off[#off + 1] = name
		else
			local line = M.META.features[f.id]
			L[#L + 1] = "- " .. name .. (line and ((lang == "ja" and "：" or ": ") .. line[lang]) or "")
		end
	end
	L[#L + 1] = t.recommendedHeading .. (lang == "ja" and "：" or ":")
	for _, r in ipairs(t.recommended) do L[#L + 1] = "- " .. r end
	L[#L + 1] = t.notesHeading .. (lang == "ja" and "：" or ":")
	for _, n in ipairs(t.notes) do L[#L + 1] = "- " .. n end
	if #off > 0 then
		L[#L + 1] = "- " .. (t.offNote:gsub("{1}", (table.concat(off, lang == "ja" and "」「" or '" and "'):gsub("%%", "%%%%"))))
	end
	L[#L + 1] = (t.licenseLine:gsub("{1}", M.META.license))
	return table.concat(L, "\n")
end

-- _metadata/modinfo.json: the game's own key set (as in its mods/release),
-- both languages in the summary and the description, the name English only
-- (see M.META)
function M.modinfoJson(features)
	local ja, en = M.META.ja, M.META.en
	local name = en.name
	local summary = en.summary .. " / " .. ja.summary
	local desc = "[English] " .. en.title .. "\n" .. M.description(features, "en")
		.. "\n\n[日本語] " .. ja.title .. "\n" .. M.description(features, "ja")
	local tags = {}
	for i, v in ipairs(M.META.tags) do tags[i] = "        " .. str(v) end
	return table.concat({
		"{",
		'    "authors": [',
		"        {",
		'            "name": ' .. str(M.META.author) .. ",",
		'            "role": "CREATOR"',
		"        }",
		"    ],",
		'    "description": ' .. str(desc) .. ",",
		'    "name": ' .. str(name) .. ",",
		'    "summary": ' .. str(summary) .. ",",
		'    "tags": [',
		table.concat(tags, ",\n"),
		"    ],",
		'    "url": ' .. str(M.META.url),
		"}",
	}, "\n") .. "\n"
end

-- The version lives in content/core/version.lua (the game reads it there
-- too) as "MAJOR.MINOR.PATCH"; tools/release.py raises it. mod.json's
-- revision is an integer the game and tools/stage.py compare (a mod.io
-- update needs a higher one), so it is derived from the version, never kept
-- by hand: MAJOR * 10000 + MINOR * 100 + PATCH (0.9.0 -> 900, 1.2.3 ->
-- 10203), in step with the version's order while MINOR and PATCH stay below
-- 100 (refused above).
M.VERSION_FILE = "content/core/version.lua"

-- major, minor, patch as numbers, or nil and why. No leading zeros, no
-- pre-release or build suffix (tools/release.py has the same rule).
function M.parseVersion(v)
	if type(v) ~= "string" then return nil, "version is not a string: " .. tostring(v) end
	local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
	if not a then return nil, "version " .. string.format("%q", v) .. " is not MAJOR.MINOR.PATCH" end
	for _, n in ipairs({ a, b, c }) do
		if #n > 1 and n:sub(1, 1) == "0" then return nil, "version " .. v .. " has a leading zero" end
	end
	a, b, c = tonumber(a), tonumber(b), tonumber(c)
	if a > 999 or b > 99 or c > 99 then return nil, "version " .. v .. ": major above 999 or minor/patch above 99" end
	return a, b, c
end

function M.revisionOf(v)
	local a, b, c = M.parseVersion(v)
	if not a then error(b, 2) end
	return a * 10000 + b * 100 + c
end

-- the version the file returns (run in an empty environment: it is data)
function M.readVersion(root)
	local text = M.readFile(root .. "/" .. M.VERSION_FILE)
	if not text then return nil, M.VERSION_FILE .. " missing" end
	local chunk, err = load(text, "=" .. M.VERSION_FILE, "t", {})
	if not chunk then return nil, err end
	local ok, v = pcall(chunk)
	if not ok then return nil, tostring(v) end
	local good, why = M.parseVersion(v)
	if not good then return nil, M.VERSION_FILE .. ": " .. why end
	return v
end

-- nil when CHANGELOG.md agrees with the version, else why: its newest
-- release heading ("## [X.Y.Z]") must be the version. None at all is fine
-- (nothing released yet); a newer or older one means version.lua or the
-- changelog was edited by hand instead of through tools/release.py.
function M.changelogMismatch(text, version)
	if not text then return nil end
	for line in (text .. "\n"):gmatch("(.-)\n") do
		local v = line:match("^## %[(%d+%.%d+%.%d+)%]")
		if v then
			if v ~= version then
				return "CHANGELOG.md's newest release is " .. v .. " but " .. M.VERSION_FILE .. " says " .. version ..
					" (release with tools/release.py)"
			end
			return nil
		end
	end
	return nil
end

-- every file this tool writes (commit_feature.sh stages these)
M.GENERATED = { "mod.json", "strings.json", "content/core/build.lua", "content/mod.script.lua", "_metadata/modinfo.json" }

-- the repository this generate.lua is in (for M.modJson without a version)
local function ownRoot()
	local src = debug.getinfo(1, "S").source
	local dir = src:match("^@(.-)/?tools/generate%.lua$")
	return dir and (dir == "" and "." or dir) or "."
end
M.ownRoot = ownRoot

-- version: "MAJOR.MINOR.PATCH"; nil = this repository's (tests)
function M.modJson(features, version)
	if version == nil then version = assert(M.readVersion(ownRoot())) end
	local L = {}
	local function add(s) L[#L + 1] = s end
	add("{")
	add('\t"modId": ' .. str(M.META.modId) .. ",")
	add('\t"revision": ' .. M.revisionOf(version) .. ',')
	add('\t"severityAdd": "None",')
	-- Critical: the mod brings a cargo type (strawberries) and an industry
	-- (the strawberry farm) of its own, and a save holding either is not
	-- expected to load without them (META notes say so)
	add('\t"severityRemove": "Critical",')
	add('\t"visible": true,')
	add('\t"cosmetic": false,')
	add('\t"dependencies": null,')
	add('\t"incompatibilities": null,')
	add('\t"options": null,')
	-- An empty fileName means the game never calls content/mod.script.lua's
	-- preRunFn, so price_index's building year table never applied (in-game
	-- check 2026-11-16). Same "<modId>::/mod.script@<fn>" form as the base's
	-- own mod.json ("::/base/mod.script@preRunFn"), the campaign missions
	-- ("urbangames_campaign_mission_01::/mod.script@preRunFn") and
	-- mod.io 6423899 ("tf3_buy_industries::/mod.script@preRunFn").
	add('\t"preRunScript": { "fileName": "hummer_age_of_mobility::/mod.script@preRunFn" },')
	add('\t"runScript": { "fileName": "hummer_age_of_mobility::/mod.script@runFn" },')
	add('\t"postRunScript": { "fileName": "hummer_age_of_mobility::/mod.script@postRunFn" },')
	local params = M.params(features)
	if #params == 0 then
		add('\t"params": []')
	else
		add('\t"params": [')
		for i, p in ipairs(params) do
			local nameKey, tipKey, valueKey = keys(p.key)
			local values = {}
			for j in ipairs(p.values) do values[j] = p.switch and (j == 1 and M.STRING_PREFIX .. "off" or M.STRING_PREFIX .. "on") or valueKey(j) end
			add("\t\t{")
			add('\t\t\t"key": ' .. str(p.key) .. ",")
			add('\t\t\t"name": ' .. str(nameKey) .. ",")
			if p.tooltip then add('\t\t\t"tooltip": ' .. str(tipKey) .. ",") end
			add('\t\t\t"uiType": ' .. str(p.uiType) .. ",")
			add('\t\t\t"values": ' .. list(values) .. ",")
			add('\t\t\t"defaultIndex": ' .. p.defaultIndex)
			add("\t\t}" .. (i < #params and "," or ""))
		end
		add("\t]")
	end
	add("}")
	return table.concat(L, "\n") .. "\n"
end

-- strings.json's rows of lang ("en" or "ja": the features' own texts):
-- { {key, text} } in file order
function M.rows(features, lang)
	local params = M.params(features, true)
	local rows = {
		{ "mod_name", M.META[lang].name },
		{ "mod_desc", M.description(features, lang) },
		{ M.STRING_PREFIX .. "off", lang == "ja" and "オフ" or "Off" },
		{ M.STRING_PREFIX .. "on", lang == "ja" and "オン" or "On" },
	}
	for _, p in ipairs(params) do
		local nameKey, tipKey, valueKey = keys(p.key)
		rows[#rows + 1] = { nameKey, p.name[lang] }
		if p.tooltip then rows[#rows + 1] = { tipKey, p.tooltip[lang] } end
		if not p.switch then
			for j, v in ipairs(p.values) do rows[#rows + 1] = { valueKey(j), v[lang] } end
		end
	end
	for _, r in ipairs(M.strings(features)) do rows[#rows + 1] = { r.key, r.text[lang] } end
	return rows
end

-- another tool of this folder (name.lua), loaded once
local function tool(name)
	if not M[name] then
		local src = debug.getinfo(1, "S").source
		local dir = src:match("^@(.-)/?generate%.lua$")
		M[name] = dofile((dir and dir ~= "" and dir or ".") .. "/" .. name .. ".lua")
	end
	return M[name]
end
-- the translation module, and the line breaks of the settings' tooltips
local function localeTool() return tool("locale") end
local function tipWrap() return tool("tip_wrap") end

-- this repository's translation files ({ lang = table }) and the errors of
-- those that cannot be read
function M.locales(root)
	return localeTool().readAll(root or M.ownRoot())
end

-- The catalogue of translatable texts (tools/locale.lua catalog) and the
-- checks of each translation file against it: byKey, order, { lang =
-- check } (errors, warnings, missing, stale)
function M.checkLocales(features, locales)
	local L = localeTool()
	-- a hidden feature is never on (registry.options), so its run-time
	-- texts are never shown: not asked of the translators (--stale, --json).
	-- One still being made (developing) runs in a development build: its
	-- are, in either build, as the translation files are the same in both
	-- (its settings' names and tooltips too: M.rows)
	local shown = {}
	for _, f in ipairs(features) do if f.hidden ~= true or f.developing == true then shown[#shown + 1] = f end end
	local byKey, order = L.catalog(M.rows(features, "en"), M.rows(features, "ja"), shown)
	local checks = {}
	local with = L.loadChecks(M.ownRoot())
	for _, lang in ipairs(L.targets()) do checks[lang] = L.check(byKey, order, lang, locales[lang] or {}, with) end
	return byKey, order, checks
end

-- locales: { lang = translation table } (nil: this repository's files;
-- {} for none). Every language of core/l10n.lua, en and ja first (as
-- they were before the others came), each key in every block: a key
-- without a translation gets the English, so the game never shows the
-- bare key. A released build's file has nothing of a feature still being
-- made (registry.withheld): what is published does not tell of it.
function M.stringsJson(features, locales)
	if locales == nil then locales = M.locales() end
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local L = localeTool()
	local there = {}
	for _, f in ipairs(features) do if not registry.withheld(f) then there[#there + 1] = f end end
	features = there
	local wrap = tipWrap().wrap
	local en = M.rows(features, "en")
	local blocks = {}
	local function block(lang, rows)
		local lines = {}
		for i, r in ipairs(rows) do
			-- only here, on the way out: the translations are held to the
			-- features' texts, whose lines stay as written
			local s = L.isSettingTip(r[1]) and wrap(r[2], lang) or r[2]
			lines[i] = "\t\t" .. str(r[1]) .. ": " .. str(s) .. (i < #rows and "," or "")
		end
		blocks[#blocks + 1] = "\t" .. str(lang) .. ": {\n" .. table.concat(lines, "\n") .. "\n\t}"
	end
	block("en", en)
	block("ja", M.rows(features, "ja"))
	for _, lang in ipairs(l10n.LANGS) do
		if not l10n.SOURCE[lang] then
			local t = locales[lang] or {}
			local rows = {}
			for i, r in ipairs(en) do rows[i] = { r[1], L.textFor(t, r[1], r[2]) } end
			block(lang, rows)
		end
	end
	return "{\n" .. table.concat(blocks, ",\n") .. "\n}\n"
end

-- djb2 over the paths and contents: stays below 2^53, so plain Lua numbers
-- are exact
function M.hash(parts)
	local h = 5381
	for _, s in ipairs(parts) do
		for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
		h = (h * 33 + 10) % 4294967296
	end
	return string.format("%08x", h)
end

-- the files the build id covers: content/**/*.lua except the two that hold it
M.BUILD_FILES_EXCLUDED = { ["content/mod.script.lua"] = true, ["content/core/build.lua"] = true }

function M.buildId(root)
	local p = assert(io.popen('cd "' .. root .. '" && find content -name "*.lua" -type f | LC_ALL=C sort'))
	local parts = {}
	for path in p:lines() do
		if not M.BUILD_FILES_EXCLUDED[path] then
			parts[#parts + 1] = path
			parts[#parts + 1] = M.readFile(root .. "/" .. path) or ""
		end
	end
	p:close()
	return M.hash(parts)
end

function M.buildLua(id)
	return "-- generated by tools/generate.lua: hash of the content Lua files\nreturn " .. str(id) .. "\n"
end

-- mod.script.lua with its BUILD line set to id
function M.modScript(text, id)
	local out, n = text:gsub('\nlocal BUILD = "[^"\n]*"', '\nlocal BUILD = ' .. str(id), 1)
	if n ~= 1 then error("content/mod.script.lua has no 'local BUILD = \"...\"' line") end
	return out
end


if root then
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local r = registry.loadIndex()
	if #r.errors > 0 then
		for _, e in ipairs(r.errors) do io.stderr:write("feature error: " .. e .. "\n") end
		os.exit(2)
	end
	-- the translation files: one that cannot be read, or breaks a rule
	-- (tools/locale.lua check), stops before anything is written
	local locales, lerrs = M.locales(root)
	local byKey, order, checks = M.checkLocales(r.list, locales)
	local L = localeTool()
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	for _, lang in ipairs(L.targets()) do
		for _, e in ipairs(checks[lang].errors) do lerrs[#lerrs + 1] = e end
		for _, w in ipairs(checks[lang].warnings) do io.stderr:write("locale warning: " .. w .. "\n") end
	end
	if #lerrs > 0 then
		for _, e in ipairs(lerrs) do io.stderr:write("locale error: " .. e .. "\n") end
		os.exit(2)
	end
	if arg[1] == "--stale" then
		-- --stale [--json DIR] [lang ...]: report only, writes no generated file
		local dir, langs, i = nil, {}, 2
		while arg[i] do
			if arg[i] == "--json" then
				dir = arg[i + 1]
				if not dir then io.stderr:write("--json needs a directory\n") os.exit(2) end
				i = i + 2
			else
				local l = arg[i]
				if not checks[l] then io.stderr:write("not a language with a translation file: " .. l .. "\n") os.exit(2) end
				langs[#langs + 1] = l
				i = i + 1
			end
		end
		if #langs == 0 then langs = L.targets() end
		if dir then os.execute('mkdir -p "' .. dir .. '"') end
		for _, lang in ipairs(langs) do
			local c = checks[lang]
			local total = #order
			print(string.format("%s: %d of %d translated, %d missing, %d stale", lang,
				total - #c.missing - #c.stale, total, #c.missing, #c.stale))
			for _, k in ipairs(c.stale) do
				print("  stale" .. (l10n.keepsStale(k) and " (old text kept)" or " (English shown)") .. ": " .. k)
			end
			if dir then
				local path = dir .. "/" .. lang .. ".json"
				local f = assert(io.open(path, "wb"))
				f:write(L.todoJson(L.todo(byKey, order, lang, locales[lang] or {}), str))
				f:close()
				print("  wrote " .. path)
			end
		end
		os.exit(0)
	end
	local version, verr = M.readVersion(root)
	if not version then
		io.stderr:write(verr .. "\n")
		os.exit(2)
	end
	local id = M.buildId(root)
	local files = { ["mod.json"] = M.modJson(r.list, version), ["strings.json"] = M.stringsJson(r.list, locales),
		["content/core/build.lua"] = M.buildLua(id),
		["_metadata/modinfo.json"] = M.modinfoJson(r.list),
		["content/mod.script.lua"] = M.modScript(assert(readFile(root .. "/content/mod.script.lua")), id) }
	local check = arg[1] == "--check"
	local stale = false
	for _, name in ipairs(M.GENERATED) do
		local path = root .. "/" .. name
		if readFile(path) ~= files[name] then
			stale = true
			if check then
				io.stderr:write(name .. " is out of date: run luajit tools/generate.lua\n")
			else
				-- _metadata/ may be missing in a fresh tree
				local dir = name:match("^(.*)/[^/]*$")
				if dir then os.execute('mkdir -p "' .. root .. "/" .. dir .. '"') end
				local f = assert(io.open(path, "wb"))
				f:write(files[name])
				f:close()
				print("wrote " .. name)
			end
		end
	end
	-- not a generated file: reported, never rewritten
	local mismatch = M.changelogMismatch(readFile(root .. "/CHANGELOG.md"), version)
	if mismatch then io.stderr:write(mismatch .. "\n") end
	if check and stale then os.exit(1) end
	if not check and not stale then print("generated files are up to date") end
	if mismatch then os.exit(1) end
end
return M
