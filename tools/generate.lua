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
-- (a feature without a line is listed by its name only, so adding a feature
-- never breaks the build; add its line here afterwards).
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
		summary = "1900〜2030年代の交通・町・公害を、時代とともに作り直す大型改修。",
		intro = "1900年から2030年代まで、交通・町・公害の関係を作り直す大型改修 MOD です。数値はテストプレイで調整を続けており、版によって変わることがあります。",
		pillars = {
			"時代とともに上がる期待：公共交通で町に着いた住民の、家から目的地までの速さ（歩く・待つ・乗り換えを含む）を、その時代の期待速度（市内と市外で別）と比べ、上回る町ほど旅客の経験値が増えます。期待速度は文化圏ごと・10年ごとの表で決まり、市内は町の中の移動に速さが求められないので早めに、市外は高速道路が当たり前になった年代で頭打ちになります（北米・欧州・日本の順。1990年代までにどの文化圏も同じ値）。乗客の遅れと駅での待ちには、バニラの住民の満足の評価がそのまま効きます。",
			"公害と豊かさ：町の公害の評価はバニラと同じく、町の範囲の公害の総量で決まります（割る広さは 5〜10 km² に収められる）。住民の公害の感度は時代とともに上がります（1900年は現代の水準の25%、文化圏ごとの時期で上がり、欧州は2010年代、北米・日本は2000年代にバニラと同じ現代の水準に）。許可1つで済む「産業の緑化」はなくしました（「公害の係数」がオンなら、緑化済みの産業の効果も消えます）。町は Lv12 以降も新しい貨物を欲しがります。",
			"文化圏：欧州・北米・日本からマップの文化圏を決め（自動は町の名前リストから。設定でも選べます）、セーブに記録します。期待速度は文化圏ごとに上がる時期が違い（北米・欧州・日本の順）、1990年代までにどの文化圏も同じ値になります。特急料金の基準（その時代の自家用車の速さ）も同じ時期に上がり、道路の車両の排ガス規制は北米・日本が欧州より10年早く始まります。公共交通への補助は欧州が厚く（1960年代から、1980年代に40%）、北米（1970年代から20%）と日本（同5%）は少なめです。",
			"船と港：貨物船とタンカーの積載量をその時代の実際の船に合わせて直し、大きい船ほど運ぶ量あたりの運行費が安く、そのかわり港で長く止まります。何でも積める貨物船の多くは港での積み下ろしが遅く、漁船・タンカー・ばら積み船のように積むものが決まった船は速く済みます。速い船ほど運行費は高くつきます。1966年からは、港に建てるコンテナヤードで、大型船の商品貨物（本・衣類・工具・食料など）の積み下ろしが速くなります。",
			"時代紹介と AoM ウィンドウ：10年ごとに、その時代の交通と公害の出来事を専用のポップアップで紹介します（欧州・北米・日本それぞれの文。期待速度・車両の排出規制・住民の公害の感度・特急料金の基準・公共交通への補助の割合が変わる年代と、産業の公害対策が出る年代は、オンの機能の分だけその行も出ます）。左上の AoM ボタンのウィンドウでは、「はじめに」のページ、ルールの説明、これまでの時代紹介を読めます。",
		},
		featuresHeading = "機能（設定で1つずつオン／オフできます。開発用のものを除き、初期値はオン）",
		-- the features off by default (the development settings: test
		-- tools, processing time meter), left out of the list above: {1} =
		-- their names, in index order
		offNote = "設定の「{1}」は開発用です（初期値はオフ）。ふだんのプレイではオフのままにしてください。",
		recommendedHeading = "併用をおすすめする MOD",
		recommended = {
			"Public Roads（mod.io 6460963）：車だけの道路は建設・維持費が無料、バス・トラムの道路と線路は有料。一般道は公共のもの、公共交通の設備は事業者の負担、という考え方がこの MOD と合います（この MOD の物価指数は道路の建設費・維持費にも掛かりますが、費用が 0 の道路は 0 のままです）。",
			"Speed Limit Tool（mod.io 6432974）：道路や線路の区間ごとに制限速度を変えられます。",
			"Industry Pollution Display（mod.io 6536959）：産業の窓と、車庫・メンテナンス設備の窓に、公害と騒音を数字で出します。産業のアップグレードの係数や低公害型のメンテナンス設備で、この MOD が変えた後の値が見えます。",
		},
		notesHeading = "注意",
		notes = {
			"新しいゲームで始めてください。ゲームの途中での導入は想定しておらず、おすすめしません。",
			"MOD を外すときは、先に設定で機能をオフにし、少し進めてセーブしてから外してください（「公害の感度を時代と文化圏で」は町の評価の値をセーブに書き込み、オフにしたときだけ元に戻します）。",
			"「低公害型のメンテナンス設備」をオフにしたり MOD を外したりすると、建てた低公害型の設備の公害・騒音・維持費は、低公害型の値のまま残ることも、標準型（バニラ）の値に戻ることもあります。設備を建て直すと標準型の値になります（もう一度オンにすれば、次に設備を変えたときに低公害型に戻ります）。",
			"「低公害型の車庫」をオフにしたり MOD を外したりしても、建てた低公害型の車庫はそのまま残ります。公害・騒音・維持費は、低公害型の値のまま残ることも、標準型（バニラ）の値に戻ることもあります（車庫を作り直すと標準型の値。もう一度オンにすれば、次に作り直したときに低公害型に戻ります）。",
			"この MOD は新しい品目「いちご」と産地「いちご農園」を足します。これらの入ったセーブは、MOD を外すと読み込めなくなる見込みです。そのため MOD を外すときの警告は「重大」です（機能をオフにしても、品目と産地は残ります）。いちごは町の商業の品目の数に入るので、いちごを求める町ではバニラの商業の品目が1つ少なくなります。",
			"ゲームのログ（stdout.txt）に [AgeOfMobility] の行を書き出します。",
			"文は日本語と英語です。作者は日本語で書き、英語は日本語から AI で訳しています。ほかの言語でゲームを遊ぶと、この MOD の文は今は英語で出ます。",
		},
		licenseLine = "ライセンス：{1}",
	},
	en = {
		name = "Age of Mobility Rework",
		title = "Age of Mobility Rework",
		summary = "Transport, towns and pollution reworked across the eras from 1900 to the 2030s, with pollution as the price of growth.",
		intro = "A large rework of transport, towns and pollution from 1900 to the 2030s. The numbers are tuned through test play and may change between versions.",
		pillars = {
			"Expectations rise with the era: residents arriving by public transport are timed from home to destination (walking, waiting and changes included) against the era's expected speed, separate for in-town and between-town trips, and towns served faster than that earn more passenger experience. The expected speed is a table by cultural region and decade: in town it levels off early, as trips within a town call for no great speed, and between towns once motorways are commonplace (first in North America, then Europe, then Japan; by the 1990s every cultural region expects the same). Vanilla's resident happiness rating still applies to passenger delays and waits at stops.",
			"Pollution and prosperity: a town's pollution is rated as in vanilla, by the total over the town's area (the area it is divided by is clamped to 5-10 km²). Residents' pollution sensitivity rises with the era (25% of the modern level in 1900, rising on each cultural region's own timing to the modern level, vanilla's, in the 2010s in Europe and the 2000s in North America and Japan). The one-permit \"industry greenify\" reward is gone (while \"Pollution factors\" is on, industries already greenified lose the effect too). Towns keep asking for new goods past level 11.",
			"Cultural region: Europe, North America or Japan, picked from the map's town name list or in the settings and recorded in the save. The expected speed rises at different times in each cultural region (North America, then Europe, then Japan) and is the same everywhere by the 1990s. The express fare threshold (the era's car speed) rises on the same timing, and road vehicles' exhaust rules start ten years earlier in North America and Japan than in Europe. Public transport subsidies are generous in Europe (from the 1960s, 40% by the 1980s) and slight in North America (20% from the 1970s) and Japan (5%).",
			"Ships and ports: cargo ships and tankers carry what the real ships of their era did; the bigger the ship, the less it costs per unit carried and the longer it stays in port; most general cargo ships, which take almost anything, are slow to load and unload, while ships built for one cargo are quick; and faster ships cost more to run. From 1966 a container yard added to a port lets large ships load and unload goods cargo (books, clothes, tools, food and the like) faster.",
			"Era introductions and the AoM window: a pop-up of its own at each new decade on the transport and pollution history of the time (its own texts for Europe, North America and Japan; in a decade where the expected speed, the vehicle emission rules, residents' pollution sensitivity, the express fare threshold or the public transport subsidy change, or a new industry pollution control comes out, a line for each of those features that is on). The AoM button at the top left opens a window with a getting-started page, the rules and the era introductions so far.",
		},
		featuresHeading = "Features (each can be switched on or off in the settings; on by default, except the development settings in the Notes)",
		offNote = 'Development settings, off by default (leave them off for normal play): "{1}".',
		recommendedHeading = "Recommended with",
		recommended = {
			"Public Roads (mod.io 6460963): car-only roads are free to build and maintain, bus and tram roads and tracks are paid. Public roads belong to everyone, transit infrastructure to the operator, which fits this mod (this mod's price index applies to road construction and upkeep too, but a road that costs nothing stays free).",
			"Speed Limit Tool (mod.io 6432974): set speed limits per road or track section.",
			"Industry Pollution Display (mod.io 6536959): shows pollution and noise as numbers in the industry window and in depot and maintenance building windows, after this mod's changes (the industry upgrade factors and clean maintenance buildings).",
		},
		notesHeading = "Notes",
		notes = {
			"Start a new game with this mod. It is not designed to be added to a game already in progress, and doing so is not recommended.",
			"Before removing the mod, switch its features off in the settings, play on a little and save (\"Pollution sensitivity by era and cultural region\" writes town rating values into the save and restores them only when switched off).",
			"After switching \"Clean maintenance buildings\" off (or removing the mod), clean maintenance buildings already built may stay clean or go back to the standard (vanilla) values; rebuilding one gives it the standard values (switched on again, it turns clean again the next time it is changed).",
			"After switching \"Clean depots\" off (or removing the mod), clean depots already built stay where they are; their pollution, noise and upkeep may stay clean or go back to the standard (vanilla) values (rebuilding one gives it the standard values; switched on again, it turns clean again the next time it is rebuilt).",
			"The mod adds a cargo, strawberries, and its source, the strawberry farm. A save that holds them is not expected to load once the mod is removed, so removing the mod raises a critical warning (switching the feature off keeps the cargo and the farm). Strawberries count among a town's commercial cargo types, so a town that asks for them has one fewer vanilla commercial cargo.",
			"Writes [AgeOfMobility] lines to the game log (stdout.txt).",
			"Texts are in Japanese and English: the author writes in Japanese, and the English is an AI translation from it. When TF3 is set to another language, the mod's texts appear in English for now.",
		},
		licenseLine = "License: {1}",
	},
	-- one line per feature id, after its name in the feature list
	features = {
		industry_auto_extend_off = { ja = "産業が自動で拡張する速さを、バニラと同じ（0.5年ごと、初期設定）・ゆっくり（1年ごと）・とてもゆっくり（2年ごと）・止める から選ぶ（閉鎖はどの設定でも起きる）。", en = "how fast industries extend on their own: same as vanilla (every 0.5 years, the default), slow (every year), very slow (every 2 years) or stop (closures happen with every setting)." },
		cleaning_plant_off = { ja = "バニラの清掃工場（範囲内の公害を出どころによらず消す）を建設メニューから外す。建てたものはそのまま動く。", en = "takes vanilla's cleaning plant (which removes all pollution in its range, whatever its source) out of the build menu; plants already built keep working." },
		greenify_off = { ja = "許可1つで産業の公害を永続で8割減らす会社報酬を外す。", en = "removes the company reward that cuts an industry's pollution by 80% for good with one permit." },
		city_flat_fare = { ja = "最低距離までの短い乗車は一律の額、それより長い乗車はバニラと同じ距離比例（初乗りなし、乗り換えるたびに払う、額は物価指数に連動）。", en = "a short ride up to the minimum distance pays one flat amount; a longer one, vanilla's distance price (no boarding charge, paid again on every change, the amount follows the price index)." },
		rank_fare_off = { ja = "会社ランクで運賃が変わらない（バニラはこの減額の強さをゲームプレイ設定「インフレ」で決めるが、AoM ではこの設定を物価と賃金の上がる速さとして使う）。", en = "fares no longer change with the company rank (vanilla sets the strength of this cut with the gameplay setting \"Inflation\"; AoM uses that setting as the speed at which prices and wages rise)." },
		late_level_demands = { ja = "Lv12 以降も2レベルごと（初期設定）に、町の欲しがる貨物が1種ずつ増える。", en = "towns gain one more demanded good every 2 levels (default) from level 12." },
		era_and_region = { ja = "文化圏を決めて記録し、10年ごとに時代を紹介する。", en = "picks and records the cultural region, introduces each new decade." },
		exposure_pollution_rating = { ja = "町の公害の評価はバニラと同じく町の範囲の公害の総量で決まり、住民の公害の感度が時代と文化圏で上がる（1900年は現代の水準の25%、欧州は2010年代、北米・日本は2000年代にバニラと同じ現代の水準）。", en = "a town's pollution rating stays vanilla's (the total over the town's area); residents' pollution sensitivity rises with era and cultural region (25% of the modern level in 1900, the modern level, vanilla's, in the 2010s in Europe and the 2000s in North America and Japan)." },
		passenger_speed_xp = { ja = "公共交通での速さが時代の期待（文化圏ごと・10年ごとの表）を上回る町ほど、旅客の経験値が増える（最大1.5倍）。", en = "towns whose transit is faster than the era's expectation (a table by cultural region and decade) earn more passenger experience (up to x1.5)." },
		price_index = { ja = "物価指数（年1.5%、インフレ「普通」のとき）を運賃・貨物の収入、建物の建設費・維持費、線路・道路・信号の維持費、車両の運行費・整備費にかけ、車両の購入価格と運行費も物価指数に合わせて上がる（運行費は購入画面に出る額のとおりに払い、乗務員の固定費と経年劣化の上乗せは別）。線路・道路（橋・トンネル・踏切を含む）の建設は、バニラの建設費との差額を建設の直後に請求する（プレビューはバニラの額のまま）。車両1台ごとに、人件費指数（年2.5%）で上がる乗務員の固定費を毎月払う。AoM ではバニラのゲームプレイ設定「インフレ」を、物価と賃金の上がる速さとして使う（「なし」0倍・「低い」0.5倍・「普通」1倍・「高い」1.2倍・「とても高い」1.4倍、両方の指数に同じ割合。バニラのランクによる運賃の減額は AoM が止めている）。", en = "the price index (1.5% a year at \"Normal\" inflation) applies to fares and freight income, building cost and upkeep, track, road and signal upkeep and vehicle running and maintenance costs, and vehicle purchase prices and running costs rise with it too (the running cost shown when buying is what is charged, the crew cost and the ageing surcharge on top); building tracks and roads (bridges, tunnels and level crossings included) is billed the difference to vanilla's construction cost right after the build (the preview shows vanilla's cost); each vehicle pays a crew cost every month that rises with the wage index (2.5% a year). AoM uses vanilla's gameplay setting \"Inflation\" as the speed at which prices and wages rise (None x0, Low x0.5, Normal x1, High x1.2, Very High x1.4, the same factor on both indices; AoM stops vanilla's rank-based fare cut)." },
		emission_factors = { ja = "産業の公害・騒音をバニラの計算に MOD の係数を掛けて決める（係数は産業のアップグレードの公害対策が決め、対策のない産業は1）。緑化の効果を消し、緑化のツールも隠す。", en = "industries' pollution and noise are the vanilla values times the mod's factors (set by the industry upgrades' pollution control; 1 without a measure); the greenify effect is dropped and the greenify tool hidden." },
		trade_record = { ja = "毎月、産業ごとの出荷の評価を読み、閾値を超えた月の数を直近の期間で記録する（記録だけで、ゲームの動きは変えない）。", en = "records each month how well every industry's output is shipped, and the months above a threshold in a recent window (it only records and changes nothing in the game)." },
		industry_closure = { ja = "産業の窓の「閉鎖する」、建設メニューのパーク（トロフィー）の「資源調査」（原料の産業）と「産業の誘致」（加工の産業）で、お金だけですぐに産業を閉鎖・誘致できる（閉鎖は買い取りと取り壊しなので誘致より高い。費用は物価指数に連動）。誘致できるのは今のマップに需要か使い道がある種類だけ。誘致が建つと、次の誘致までマップ全体でバニラのマーケティングキャンペーンと同じクールダウン（初期設定 5年）がある（2つのタブで共通）。", en = "\"Close\" in the industry window, and the \"Prospecting\" (raw industries) and \"Industry attraction\" (processing works) tabs of the build menu's perks (the trophy), close or attract an industry at once, for money alone (a closure buys and pulls down the works, so it costs more; both follow the price index); only the types the map has a demand or a use for can be attracted. Once an attraction is built, the next one anywhere on the map, in either tab, waits the same cooldown as vanilla's marketing campaign (5 years by default)." },
		industry_upgrades = { ja = "産業の窓の「公害対策」のカードでその時代の公害対策（1900〜2030年の7レベル）を、「増産」のカードで増産（バニラのブースター、7レベル）を、「在庫の増強」のカードで在庫の増強（3レベル、貨物も取引量も要らず、設置費は維持費の2年分）を付けられる。公害対策と増産は貨物を消費している間だけ効き、増産は取引量（運び出した産物の個数。生産能力の何年分かの個数が要る）をためて1レベルずつ（原料産業の増産は労働者の定員を30〜150人に増やし、路線で着いた労働者が足りていて、魚・肉・野菜・缶詰のどれか1つを消費している間だけ効き、取引量は要らない）。お金は設置と毎月の維持費。公害対策は、その時代の最新の技術だけを入れられ、入れた対策は時代が進んでも残る。増産と在庫の増強は1回に1レベルずつ。増産の取引量は必要取引量（次のレベルに要る量）までしかたまらず、次のレベルが出る年まではたまらない。上げると使い、上げた後の取引で次の分をためる。", en = "the industry window's \"Pollution control\" card fits pollution control of the era (seven levels, 1900 to 2030), its \"Output boost\" card an output boost (a vanilla booster, seven levels) and its \"Storage\" card bigger storage (three levels, neither cargo nor trade volume, a fitting of two years' upkeep); pollution control and the boost work only while they consume their cargo, the boost level by level from the trade volume (the number of items shipped; a level needs so many years of production capacity; a raw industry's boost instead raises its workers' places to 30-150 and works only while enough workers arrive by line and it consumes any one of fish, meat, vegetables and canned food, with no trade volume); it costs money to fit and every month. Pollution control can only be fitted with the era's newest technology, and a fitted measure stays as the years pass. The boost and storage go up one level at a time; the boost's trade volume builds up only to the required trade volume (what the next level needs) and only once the next level is out; a level up spends it, and the trade after it saves for the next." },
		clean_maintenance = { ja = "道路・鉄道・船のメンテナンス設備に、公害と騒音が少なく維持費が高い低公害型を足す（1970年から。建設メニューで標準型の隣、アイコンに緑の葉のバッジ。見た目は同じ）。", en = "adds a clean type of the road, rail and water maintenance buildings with less pollution and noise and a higher upkeep (from 1970; in the build menu next to the standard one, its icon marked with a green leaf; it looks the same)." },
		clean_depot = { ja = "道路（バス・トラック）・トラム・鉄道・船の車庫に、公害と騒音が少なく維持費が高い低公害型を足す（1970年から。建設メニューで標準型の隣、アイコンに緑の葉のバッジ。見た目は同じ）。", en = "adds a clean type of the road (bus and truck), tram, rail and water depots with less pollution and noise and a higher upkeep (from 1970; in the build menu next to the standard one, its icon marked with a green leaf; it looks the same)." },
		vehicle_emissions = { ja = "車両の公害・騒音を駆動方式と年式で決め直す（電気、内燃機関、蒸気の順に汚い。新しい車両ほどきれいで静か）。道路の車両の排ガス規制は1990年代から段階的に（北米・日本は10年早い）。バラ積みの貨車とダンプは止まっていても粉じんを出す（1990年代から減る）。", en = "vehicles' pollution and noise follow their drive and year (electric, then combustion, then steam; newer is cleaner and quieter); road vehicles' exhaust rules tighten in steps from the 1990s (ten years earlier in North America and Japan); open bulk wagons and dump trucks raise dust even when standing (less from the 1990s)." },
		express_fare = { ja = "路線の停車込みの平均速度（鉄道でいう表定速度）を毎月、その時代の自家用車の速さ×係数（基準。自家用車がまだ遅い時代は下限の特急 50 km/h・急行 40 km/h）と比べ、基準の0.8倍以上を「急行」（運賃 +15%）、基準以上を「特急」（+30%〜+60%、時代とともに上がる）、1981年からは 150 km/h 以上の鉄道の路線を「超特急」（+100%）にして乗客全員から割増を取る（初期設定は鉄道の路線だけで、ライトレールを除く。設定でトラム・バスなども）。", en = "every month each line's average speed with stops (the scheduled speed, as railways say) is compared with the era's car speed x a factor (the threshold; while cars are still slow, a floor of limited express 50 km/h, express 40 km/h): from 0.8 of it a line is an express (fares +15%), at it a limited express (+30% to +60%, rising with the era), and from 1981 a railway line at 150 km/h or more a super express (+100%), a surcharge on every passenger (railways only by default, light rail left out; trams, buses and more in the settings)." },
		transit_subsidy = { ja = "旅客を運ぶ路線（バス・トラム・旅客列車・旅客船・旅客機）の車両の費用（物価指数で上がった分を含む運行費・整備費と、乗務員の固定費・経年劣化の上乗せ）の一部を、毎月、補助金として払い戻す（貨物は対象外）。割合は文化圏と年代で決まる（欧州は1960年代から最大40%、北米は1970年代から20%、日本は1970年代から5%）。", en = "a share of what the vehicles of passenger lines (buses, trams, passenger trains, ships and planes) cost (their running and maintenance costs, with what the price index adds, plus the crew cost and ageing surcharge) comes back every month as a subsidy (none for freight); the share depends on the cultural region and the decade (Europe from the 1960s, up to 40%; North America 20% and Japan 5% from the 1970s)." },
		vehicle_aging = { ja = "耐用年数を過ぎた車両は、約10年かけて運行費が最大2倍、騒音と公害が最大1.5倍になる。買い替えれば元に戻る。", en = "vehicles past their lifespan get dearer to run (up to x2) and noisier and dirtier (up to x1.5) over about 10 years; replacing one resets it." },
		vehicle_lifespans = { ja = "車両の耐用年数を種類ごとの現実の目安に（バス・トラック15年、鉄道35年、船30年、飛行機25年。トラムはバニラの値、短くはしない）。", en = "vehicle lifespans follow a realistic guide per kind (buses and trucks 15 years, rail 35, ships 30, planes 25; trams keep vanilla's, none is shortened)." },
		prosperity_xp = { ja = "Lv12 以上の町で、需要する貨物が安定して届く種類が多いほど、公共交通の到着の経験値が増える（最大1.5倍）。", en = "in towns of level 12 and up, transit arrivals give more experience the more of the demanded cargo types arrive steadily (up to x1.5)." },
		station_emissions = { ja = "駅・停留所・ターミナルの建物やホームが出す公害を約1/4、騒音を約1/2にする（公害の主役は車両。値は駅を建てた時点で決まる）。", en = "stations, stops and terminals make about 1/4 of their vanilla pollution and 1/2 of their noise (the vehicles carry the emissions; the values are fixed when a station is built)." },
		cargo_freshness = { ja = "期限が1286秒以下の生鮮貨物（肉・飲料・魚・野菜など）が町に届いたとき、期限の残りが多いほど割増運賃と町の経験値が増える（残り50%以上で最大1.3倍、期限切れは1倍でペナルティなし）。町・品目ごとに月の需要の量までの個数だけ。", en = "perishable cargo (deadline 1286 s or less: meat, beverages, fish, vegetables and the like) delivered to a town earns a surcharge and extra town experience the more of its deadline is left (up to x1.3 with half or more left; late items x1, no penalty), only up to the month's demand per town and cargo type." },
		strawberries = { ja = "新しい生鮮の品目「いちご」（期限450秒、1個あたりの町の経験値はバニラの野菜の8倍）と産地「いちご農園」を足す。1910年に一番大きい町がいちごを求めるようになり、少し離れたほかの町の近くに農園が1つ拓かれる。", en = "adds a new fresh cargo, strawberries (450 s deadline; each item earns eight times the town experience of vanilla's vegetables), and its source, the strawberry farm. In 1910 the biggest town starts asking for strawberries, and a single farm opens near another town some way off." },
		prospecting_off = { ja = "バニラの資源調査（会社のランクの報酬。資源ごとに1回きりで、6か月のうちに見つかるかどうかは運次第）を建設メニューと報酬の一覧から外す。原料の産業は、「産業の閉鎖と誘致」がオンなら、パークの「資源調査」タブで誘致する。", en = "takes vanilla's prospecting (a company rank reward, once per resource, that may or may not find anything) out of the build menu and the rank rewards; with \"Closing and attracting industries\" on, raw industries are attracted from the perks' \"Prospecting\" tab instead." },
		industry_spawn_weights = { ja = "新しい産業が出る場所の好みを傾ける。人手の要る加工の工場は町の近くに、原料の産業は町から遠く離れすぎず（すぐそばは避けて）、同じ種類の近くに出やすくなる（場所を選ぶのはバニラ。今ある産業は動かない）。", en = "tilts where new industries prefer to appear: processing works that need workers towards the towns, raw industries not so far from towns (still off their doorsteps) and near their own kind (vanilla still picks the spot; existing industries do not move)." },
		era_bgm = { ja = "10年ごとに、その時代に流行った様式の BGM（各年代3曲）に切り替える。手で選んだプレイリストは残す。", en = "switches to music in the style of each decade (three tracks per decade); a playlist picked by hand is kept." },
		aom_window = { ja = "左上の AoM ボタンで、「はじめに」・ルールの説明・これまでの時代紹介のウィンドウを開く。新しいゲームでは最初に1回「はじめに」で開き、新しい年代の時代紹介は専用のポップアップで出す。鉄道の車庫と船舶格納庫を、それぞれ最初に建てたときに、バニラと違う決まりを短く伝えるルールのヒントを出す（「はじめに」のチェックで切り替え）。", en = "the AoM button at the top left opens a window with a getting-started page, the rules and the era introductions so far; it opens once on the getting-started page in a new game, and each new decade's introduction comes as a pop-up of its own; a rule hint, a few lines on a rule that differs from vanilla, opens when the first rail depot and the first ship depot are built (switched by the check in \"Getting started\")." },
		ship_rework = { ja = "貨物船とタンカーの積載量を時代に合わせ、すべての船の運行費を速さと大きさで決め直す（大きい船ほど運ぶ量あたり安い）。積めるものが変わる船があり、漁場には小型船だけが着ける。1966年から港にコンテナヤード（大型船だけ、商品貨物の積込速度8倍、荷下ろしも同じ。ばら積み貨物は遅い）を建てられる。商品貨物だけのコンテナ船が3隻になり、旅客の小型船を2隻（小型連絡船・快速艇）足す。", en = "cargo ships and tankers carry what their era's ships did, and every ship's running costs follow its speed and size (bigger ships cost less per unit carried); some ships change what they carry, and only small ships can use fishing grounds; from 1966 a container yard can be added to a port (large ships only, goods cargo loads 8 times as fast, and unloads as fast; bulk cargo more slowly); three ships carry goods cargo only, as container ships; two small passenger boats (Small Ferry, Motor Launch) are added." },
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
function M.params(features)
	local registry = require "hummer_age_of_mobility::/core/registry.lua"
	local out = {}
	for _, f in ipairs(features) do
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
	for _, p in ipairs(t.pillars) do L[#L + 1] = "■ " .. p end
	L[#L + 1] = t.featuresHeading .. (lang == "ja" and "：" or ":")
	-- the heading says on by default but for the development settings: a
	-- feature off by default (for development) is named in the notes instead
	local off = {}
	for _, f in ipairs(features) do
		local name = f.name and f.name[lang] or f.id
		if f.defaultEnabled == false then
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
		L[#L + 1] = "- " .. (t.offNote:gsub("{1}", (table.concat(off, lang == "ja" and "」「" or "\", \""):gsub("%%", "%%%%"))))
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
	local params = M.params(features)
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

-- the translation module (tools/locale.lua), next to this file
local function localeTool()
	if not M.locale then
		local src = debug.getinfo(1, "S").source
		local dir = src:match("^@(.-)/?generate%.lua$")
		M.locale = dofile((dir and dir ~= "" and dir or ".") .. "/locale.lua")
	end
	return M.locale
end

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
	local byKey, order = L.catalog(M.rows(features, "en"), M.rows(features, "ja"), features)
	local checks = {}
	for _, lang in ipairs(L.targets()) do checks[lang] = L.check(byKey, order, lang, locales[lang] or {}) end
	return byKey, order, checks
end

-- locales: { lang = translation table } (nil: this repository's files;
-- {} for none). Every language of core/l10n.lua, en and ja first (as
-- they were before the others came), each key in every block: a key
-- without a translation gets the English, so the game never shows the
-- bare key.
function M.stringsJson(features, locales)
	if locales == nil then locales = M.locales() end
	local l10n = require "hummer_age_of_mobility::/core/l10n.lua"
	local L = localeTool()
	local en = M.rows(features, "en")
	local blocks = {}
	local function block(lang, rows)
		local lines = {}
		for i, r in ipairs(rows) do lines[i] = "\t\t" .. str(r[1]) .. ": " .. str(r[2]) .. (i < #rows and "," or "") end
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
			print(string.format("%s: %d of %d translated, %d missing, %d stale", lang,
				#order - #c.missing - #c.stale, #order, #c.missing, #c.stale))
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
