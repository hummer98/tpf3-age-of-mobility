-- The rule tabs of the AoM window, as data: a tab is shown when at least
-- one of its features is in the index, and a line only for a feature in
-- the index (nothing is written about what is not built yet). A new
-- feature gets its lines in the tab it belongs to; a new subject gets a
-- tab here. Texts are { ja, en } like every feature text; M.strings()
-- flattens them into aom_window's F.strings (strings.json), and view.lua
-- reads them through _() with these tables as the fallback.
--
-- Each tab reads in four parts (the UI design's content plan,
-- D-20261117-19 J-14):
-- the background (why the rules are so), the rules (condition -> result),
-- the values of this game, the hints (where to look or what to do); then
-- the tab's features with their state. A sentence is in one part only.
--
-- Tab fields:
--   key         tab id (F.strings keys tab_<key>_...)
--   title       the tab's label
--   background  the "why" paragraphs, in order: { bg = <id> } is one of
--               the approved paragraphs of backgrounds.lua (written there
--               from the draft by an external tool,
--               never by hand), { ja, en } one of this file's own;
--               needs = { ids }: shown only when one of them is in the index
--               { sub = { ja, en } } a small heading over the paragraphs
--               after it (up to the next one), left out when none of them
--               is shown; tabs.BG_SHOWN counts paragraphs, not headings
--   rulesTitle  the rules part's heading
--   groups      { { title = { ja, en } or nil, rows = { row } } }: the rules
--               under small headings (J-2); a row is { needs, cond, res,
--               option }: cond -> res, both { ja, en }; option = { id, key }:
--               {1} in them is that setting's label as the player chose it
--               (view.lua input.optionLabel); a group with no row shown goes
--   rules       a table view.lua adds under the rows (expected: the expected
--               speeds by decade, ratings: the six town ratings, regions: what the cultural
--               region changes, inflation: the inflation levels' rates)
--   live        which "now in this game" block view.lua adds (speed,
--               pollution, growth, economy, era); nil for none
--   hints       { { needs, ja, en } }: one line each
--   features    { { id } }: the features the tab is about, listed last
--               with their state
-- the explanation of vanilla's inflation setting is the core's, so every
-- place says the same (D-20261117-05)
local priceIndex = require "hummer_age_of_mobility::/core/price_index.lua"
local about = require "hummer_age_of_mobility::/features/aom_window/about.lua"
local rawBoost = require "hummer_age_of_mobility::/features/industry_upgrades/raw_boost.lua"

local M = {}

-- The approved background paragraphs (id -> { ja, en }), nil when the file
-- is missing or broken: the tabs then show their own paragraphs only, and
-- the window still opens (tests: a missing file).
M.BACKGROUNDS_PATH = "hummer_age_of_mobility::/features/aom_window/backgrounds.lua"
function M.loadBackgrounds(path)
	local ok, m = pcall(require, path or M.BACKGROUNDS_PATH)
	if ok and type(m) == "table" and type(m.TEXTS) == "table" then return m end
	return nil
end
M.BACKGROUNDS = M.loadBackgrounds()

-- cond.tip: the condition's tooltip { ja, en } (kept apart from its text);
-- cond.tmpl: the result's text to fill from the steps when they allow
-- (view.lua boostPollution);
-- chips: a list the result shows as cargo icons and names instead of a text
-- (view.lua: "fresh" = this game's perishable cargo)
local function row(needs, cond, res, option, chips)
	local tip, tmpl = cond.tip, cond.tmpl
	if tip or tmpl then cond = { ja = cond.ja, en = cond.en } end
	return { needs = needs, cond = cond, res = res, option = option, tip = tip, tmpl = tmpl, chips = chips }
end

-- How many background paragraphs a tab shows before base's fold ("N more"
-- opens the rest): the UI review A3 (2026-11-17), economy has eight. nil
-- for a tab: all shown. The number is open with 0c: change it here.
M.BG_SHOWN = { economy = 3 }
-- Tabs whose rule groups fold one by one, the first open (the UI review
-- 22: the pollution tab ran four to five screens); rulesGroup in a tab: the
-- group its table (rules) goes under.
M.GROUP_FOLD = { pollution = true, economy = true }
-- how many of those groups are open at first (two in the large window)
M.GROUP_OPEN = 2

M.TABS = {
	{
		key = "speed",
		title = { ja = "期待速度と速達性", en = "Expected speed" },
		-- The table is designed (passenger_speed_xp/expected_speed.lua): car
		-- speeds and road limits were a reference when it was drawn up, not
		-- its source (D-20261116-30), so the text says what shaped it (when
		-- something becomes ordinary for most people) and never derives the
		-- expectation from the car.
		background = {
			{ sub = { ja = "時代とともに縮む「当たり前の時間」", en = "Shrinking 'normal' journey times" } },
			{
				needs = { "passenger_speed_xp" },
				ja = "人々が交通に期待する速さは、時代とともに変わっていきます。現代においては東海道新幹線で2時間半ほどの東京〜大阪も、1950年代には特急で7〜8時間かかり、それが普通の旅でした。旅人たちの「目的地に着くまでの当たり前の時間」が縮んでいくのは、ぜいたくであると同時に必然でもあります。運輸という世界が、コストとスピードの激しい競争に絶えずさらされてきたことの表れといえるでしょう。",
				en = "How fast people expect to travel changes with the times. London to Edinburgh, about four and a half hours by train today, took around seven in the 1950s, and that was an ordinary journey. That travellers' sense of a normal journey time keeps shrinking is a luxury and a necessity at once: a sign that transport has always been fiercely competitive on cost and speed.",
			},
			{ sub = { ja = "速さに報いる仕組み", en = "Rewarding speed" } },
			{ bg = "S-B1", needs = { "passenger_speed_xp" } },
			{ sub = { ja = "期待速度の決め方", en = "How the expected speed is set" } },
			{ bg = "S-B2", needs = { "passenger_speed_xp" } },
			{
				needs = { "passenger_speed_xp" },
				ja = "下の表は、ゲームの中で住民の期待がどう移り変わるかの目安です。新しい車や道路が庶民に普及して当たり前になる時期を考えて作り、登場する車両の時期、自家用車の速さ、道路の制限速度の移り変わりを参考にしました。",
				en = "The table below is a guide to how residents' expectations change in the game. It was drawn up around when new cars and roads spread to ordinary people and became normal, taking the arrival of vehicles, car speeds and road speed limits over the years as a reference.",
			},
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		-- {1}..{4}: passenger_speed_xp's tuning (view.lua: the transfer
		-- minutes, the months, the full ratio, the largest multiplier)
		groups = {
			{ rows = {
				row({ "passenger_speed_xp" }, { ja = "住民が公共交通でほかの町から着く", en = "A resident arrives by public transport from another town" },
					{ ja = "家から目的地までの速さ（歩く・待つ・乗り換えを含む）を、その時代の期待速度と比べます", en = "Their speed from home to destination (walking, waiting and changes included) is compared with the era's expected speed" }),
				row({ "passenger_speed_xp" }, { ja = "期待速度", en = "The expected speed" },
					{ ja = "市外（ほかの町から）の移動だけ。10年ごとに変わり、今の文化圏の値を使います", en = "Trips between towns only (from another town); it changes every decade, with the current cultural region's values" }),
				row({ "passenger_speed_xp" }, { ja = "期待速度が上がる時期", en = "When the expected speed rises" },
					{ ja = "北米 → 欧州 → 日本 の順。最後はどの文化圏も同じ値", en = "North America first, then Europe, then Japan; every cultural region ends on the same values" }),
				row({ "passenger_speed_xp" }, { ja = "乗り換え1回", en = "Each change" },
					{ ja = "+{1}分を足して測ります", en = "+{1} minutes on the trip" }),
				row({ "passenger_speed_xp" }, { ja = "直近{2}か月の比（実際の速さ ÷ 期待速度）が 1 を超える町", en = "Towns whose ratio over the last {2} months (actual speed / expected) is above 1" },
					{ ja = "ほかの町から公共交通で着いた旅客の経験値が増えます", en = "Passengers arriving by public transport from other towns give more experience" }),
				row({ "passenger_speed_xp" }, { ja = "比が {3}", en = "A ratio of {3}" },
					{ ja = "経験値 最大 ×{4}（月1回）", en = "Experience up to x{4} (monthly)" }),
				row({ "passenger_speed_xp" }, { ja = "期待より遅い町", en = "Towns slower than expected" },
					{ ja = "経験値は減りません（上乗せだけ）", en = "Lose no experience (a bonus only)" }),
				row({ "passenger_speed_xp" }, { ja = "件数の少ない町", en = "Towns with few trips" },
					{ ja = "住民を抜き取って測るので、効果が弱まります", en = "Residents are sampled, so the effect is weaker" }),
			} },
		},
		rules = "expected",
		live = "speed",
		hints = {
			{ needs = { "passenger_speed_xp" }, ja = "地下鉄や高架で道路から離れた路線、速い都市間路線、乗り換えの少ない路線網が効きます。", en = "Lines off the road (metro, elevated), fast intercity lines and networks with few changes pay off." },
		},
		features = { { id = "passenger_speed_xp" } },
	},
	{
		key = "pollution",
		title = { ja = "公害と産業", en = "Pollution and industry" },
		background = {
			{ sub = { ja = "時代とともに上がる公害の感度", en = "Sensitivity rising with the era" } },
			{
				needs = { "exposure_pollution_rating" },
				ja = "近代の運送業と製造業の歴史は、「公害との戦い」だったといっても過言ではないでしょう。ところがバニラでは、住民が公害をどれだけ気にするか（公害の感度）が1900年も現代も同じです。蒸気機関車が黒煙を上げて町の中を走っても、住民は20世紀の初めと21世紀とで同じ反応をするので、違和感がぬぐえませんでした。そこでこの MOD では、時代とともに住民の公害を見る目が厳しくなるようにしました。上がる量は、前の10年までに出た最新の公害対策を入れれば、1900年の対策なしの産業より悪くならない範囲にしてあります。上がり方は、それぞれの文化圏の史実の公害問題を参考に変えていて、いちばん急に厳しくなるのは日本です。",
				en = "It is no exaggeration to say that the modern history of transport and manufacturing was a battle against pollution. Yet in vanilla, how much residents mind pollution (the pollution sensitivity) is the same in 1900 as today: a steam engine trailing black smoke through town draws the same reaction in the early 20th century as in the 21st, which never felt right. So in this mod residents grow stricter about pollution as the eras pass. The rise is no more than the newest control released in an earlier decade takes back, so an industry fitted with it is no worse than an untreated one of 1900. The curve differs by cultural region, after each region's own history of pollution, and steepens most sharply in Japan.",
			},
			{ sub = { ja = "産業の公害と育て方", en = "Industry pollution and growth" } },
			{ bg = "P-B2", needs = { "industry_upgrades" } },
			{ bg = "P-B1", needs = { "industry_auto_extend_off" } },
			{ sub = { ja = "車両と駅", en = "Vehicles and stations" } },
			{ bg = "P-B3", needs = { "vehicle_emissions", "station_emissions" } },
			{ sub = { ja = "そのほかの公害対策", en = "Other pollution measures" } },
			{ bg = "P-B6", needs = { "clean_maintenance", "clean_depot" } },
			{ bg = "P-B7", needs = { "greenify_off", "emission_factors" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			{ title = { ja = "公害の評価", en = "The pollution rating" }, rows = {
				row({ "exposure_pollution_rating" }, { ja = "町の公害の評価", en = "A town's pollution rating" },
					{ ja = "バニラと同じく、町の範囲の公害の総量で決まります。下の感度がそれに掛かります", en = "As in vanilla, the total pollution over the town's area; the sensitivity below scales it" }),
				row({ "exposure_pollution_rating" }, { ja = "住民の公害の感度（難易度の値に掛ける）", en = "Residents' pollution sensitivity (times the difficulty value)" },
					{ ja = "時代と文化圏の表で、10年単位で上がります。1900年は現代の水準の25%", en = "Rises by decades, from a table by era and cultural region; 25% of the modern level in 1900" }),
				row({ "exposure_pollution_rating" }, { ja = "現代の水準（100%、バニラと同じ）に届く年代", en = "When it reaches the modern level (100%, vanilla's)" },
					{ ja = "欧州は2010年代、北米・日本は2000年代", en = "The 2010s in Europe, the 2000s in North America and Japan" }),
				row({ "exposure_pollution_rating" }, { ja = "文化圏を変える", en = "The cultural region is changed" },
					{ ja = "感度は5年かけて新しい文化圏の値へ移ります", en = "The sensitivity moves to the new cultural region's over 5 years" }),
			} },
			{ title = { ja = "車両と駅", en = "Vehicles and stations" }, rows = {
				row({ "vehicle_emissions" }, { ja = "車両の公害・騒音", en = "Vehicles' pollution and noise" },
					{ ja = "駆動方式と年式で決まります（全体の倍率 {1}）", en = "Follow their drive and year (overall {1})" }, { "vehicle_emissions", "scale" }),
				row({ "vehicle_emissions" }, { ja = "駆動方式", en = "Drives" },
					{ ja = "蒸気 ＞ 内燃機関（ガソリン・ディーゼル）＞ 電気（ほぼ公害なし）の順に汚い。同じ方式なら新しいほど、同じ人数あたりきれいで静か", en = "Steam is dirtiest, then combustion (petrol and diesel), then electric (nearly clean); within a drive, newer vehicles are cleaner and quieter per passenger" }),
				row({ "vehicle_emissions" }, { ja = "道路の内燃機関の車両", en = "Road combustion vehicles" },
					{ ja = "1990・2000・2010年代に排ガスが減ります（北米・日本は10年早い）。ディーゼル列車は遅れて少しだけ減ります", en = "Their exhaust falls in the 1990s, 2000s and 2010s (ten years earlier in North America and Japan); diesel trains' later and less" }),
				row({ "vehicle_emissions" }, { ja = "電気の車両", en = "Electric vehicles" },
					{ ja = "1970・1990・2010年代に静かになります", en = "Get quieter in the 1970s, 1990s and 2010s" }),
				row({ "vehicle_emissions" }, { ja = "バラ積みの貨車（鉄道・トラム）とダンプ", en = "Open bulk wagons (rail and tram) and dump trucks" },
					{ ja = "止まっていても粉じん（公害）を出します（設定「バラ積みの粉じん」）。1990年代から減り、2010年代以降はほぼ出ません", en = "Raise dust (pollution) even when standing (setting \"Bulk load dust\"); less from the 1990s, almost none from the 2010s" }),
				row({ "vehicle_emissions" }, { ja = "ほかの貨車", en = "Other wagons" },
					{ ja = "穀物・セメント専用の貨車（ほかの MOD など）は粉じんが軽め。汎用・有蓋・液体・長物の貨車は出しません", en = "Wagons made for grain or cement only (as in other mods) raise less dust; universal, box, tank and flatbed wagons none" }),
				row({ "vehicle_emissions" }, { ja = "全体の倍率 ×1.0", en = "Overall x1.0" },
					{ ja = "道路の車両の平均がバニラと同じ（欧州の年代で。北米・日本は1980〜2009年の車両の分だけ低い）。騒音の値は音の強さで、2倍で +3 dB", en = "Road vehicles average the same as vanilla (with Europe's decades; in North America and Japan the 1980-2009 vehicles make it lower). Noise values are sound intensity: twice is +3 dB" }),
				row({ "station_emissions" }, { ja = "駅・停留所・ターミナル（旅客も貨物も）の建物とホーム", en = "Stations, stops and terminals (passenger and cargo)" },
					{ ja = "公害 {1}、騒音は控えめ（バニラに対して）", en = "{1} of their vanilla pollution, and less noise" }, { "station_emissions", "pollution" }),
				row({ "station_emissions" }, { ja = "駅を建てる", en = "A station is built" },
					{ ja = "その時点で値が決まります。既存の駅は、建て替える（モジュールを足す・外す）まで変わりません", en = "Its values are fixed then; an existing station changes only when rebuilt (a module added or removed)" }),
			} },
			{ title = { ja = "低公害型の設備", en = "Clean buildings" }, rows = {
				row({ "clean_maintenance" }, { ja = "メンテナンス設備（道路・鉄道・船）", en = "Maintenance buildings (road, rail, water)" },
					{ ja = "1970年から、建設メニューで標準型の隣にある低公害型（緑の葉のバッジ）を建てられます", en = "From 1970, a clean type, marked with a green leaf, can be built next to the standard one in the build menu" }),
				row({ "clean_maintenance" }, { ja = "低公害型のメンテナンス設備", en = "Clean maintenance buildings" },
					{ ja = "公害・騒音 {1}（標準型＝バニラに対して）、維持費は高くなります。見た目と働きは標準型と同じです", en = "{1} of the standard (vanilla) type's pollution and noise, at a higher upkeep; they look and work like the standard ones" }, { "clean_maintenance", "emissions" }),
				row({ "clean_depot" }, { ja = "車庫（道路・トラム・鉄道・船）", en = "Depots (road, tram, rail, water)" },
					{ ja = "1970年から、建設メニューで標準型の隣にある低公害型（緑の葉のバッジ）を建てられます", en = "From 1970, a clean type, marked with a green leaf, can be built next to the standard one in the build menu" }),
				row({ "clean_depot" }, { ja = "低公害型の車庫", en = "Clean depots" },
					{ ja = "公害・騒音 {1}（標準型＝バニラに対して）、維持費は高くなります。見た目と働きは標準型と同じです", en = "{1} of the standard (vanilla) type's pollution and noise, at a higher upkeep; they look and work like the standard ones" }, { "clean_depot", "emissions" }),
			} },
			{ title = { ja = "産業の拡張と閉鎖", en = "Industry growth and closure" }, rows = {
				-- the speed as chosen ({1}); "Stop" (value 0) has a line of its
				-- own (option.alt, view.lua) (D-20261118-23)
				row({ "industry_auto_extend_off" }, { ja = "産業の自動拡張", en = "Industries extending by themselves" },
					{ ja = "よく運ばれる産業ほど、設定の間隔（今は「{1}」）ごとに、確率で1レベル上がります", en = "The better an industry is served, the likelier it goes up a level at each interval of the setting (now \"{1}\")" },
					{ "industry_auto_extend_off", "speed", alt = { value = 0, res = { ja = "設定で「止める」にしているので、自動では拡張しません。育てるのは増産と在庫の増強です", en = "Set to \"Stop\": industries do not extend on their own; they grow through the output boost and storage" } } }),
				row({ "industry_auto_extend_off" }, { ja = "産業の閉鎖", en = "Industry closures" },
					{ ja = "バニラと同じく起きます", en = "Happen as in vanilla" }),
				row({ "industry_closure" }, { ja = "お金を払って閉鎖する", en = "Closing an industry for money" },
					{ ja = "工場を買い取って撤去します。費用は 基準額 × 産業のレベル × 物価指数（誘致よりかなり高いが、序盤でも払える額）", en = "Buys and removes the works, for the base amount x the industry's level x the price index (much more than an attraction, but affordable early on)" }),
				row({ "industry_closure" }, { ja = "お金を払って誘致する", en = "Attracting an industry for money" },
					{ ja = "建設メニューのパーク（トロフィー）で、原料の産業は「資源調査」、加工の産業は「産業の誘致」のタブから産業を選び、地図で町を2回クリック。置き場所はバニラが町の近くに決めます。置けなかったときは請求しません。費用は物価指数に連動。選べるのは今のマップに需要か使い道がある種類だけ（その産物を町が求めている、マップの産業が原料として使っている、またはもうマップにある。ほかは灰色で押せず、理由が出ます）", en = "Pick the industry in the build menu under \"Perks\", a raw one in \"Prospecting\" or a processing works in \"Industry attraction\", and click a town on the map twice. Vanilla picks its spot near the town, and nothing is billed when it cannot be placed; the cost follows the price index. Only the types the map has a demand or a use for can be picked (a town demands their cargo, an industry on the map takes it in, or one is on the map already); the rest are greyed, with the reason" }),
				row({ "industry_closure" }, { ja = "誘致が建つ", en = "An attracted industry is built" },
					{ ja = "次の誘致まで、マップ全体でクールダウン（2つのタブで共通。初期設定はバニラのマーケティングキャンペーンと同じ5年、設定でなし・×0.5・×2）。閉鎖に待ち時間はありません", en = "The next one anywhere on the map, from either tab, waits a cooldown (by default vanilla's marketing campaign's 5 years; none, x0.5 or x2 in the settings); closures do not wait" }),
				-- the right side follows industry_closure's switch: without the
				-- attraction there is no Prospecting tab to point at
				row({ "prospecting_off" }, { ja = "バニラの資源調査（運次第の会社ランクの報酬）", en = "Vanilla's prospecting (a company rank reward left to luck)" },
					{ ja = "なくします。原料の産業は「資源調査」のタブで誘致します。すでに始めた資源調査は、そのまま続きます", en = "Gone; raw industries are attracted from the \"Prospecting\" tab. A prospection already started goes on" },
					{ "industry_closure", "enabled", alt = { value = false, res = { ja = "なくします。原料の産業は、バニラが自然に出すものだけになります", en = "Gone; the only new raw industries are the ones vanilla places by itself" } } }),
				row({ "industry_closure" }, { ja = "道路の後片付け", en = "Roads left behind" },
					{ ja = "バニラの閉鎖と同じ", en = "Cleared as in vanilla's own closure" }),
			} },
			-- steps: the table of its levels first (view.lua stepTable), made from
			-- industry_upgrades' own STEPS, so the levels, years, cargo and
			-- effects follow the feature
			{ title = { ja = "産業の公害対策", en = "Industry pollution control" }, steps = "pollution", rows = {
				row({ "industry_upgrades" }, { ja = "貨物を消費している間", en = "While it consumes its cargo" },
					{ ja = "公害と騒音が下がります。途切れたら、対策のない状態に戻るだけ", en = "Pollution and noise are lower; when the cargo runs out, the industry is back to how it was without it" }),
				row({ "industry_upgrades" }, { ja = "お金", en = "Money" },
					{ ja = "設置の費用と毎月の維持費（維持費は産業の公害の大きさに比例）", en = "The fitting and a monthly upkeep (the upkeep follows the industry's pollution)" }),
				row({ "industry_upgrades" }, { ja = "入れられる対策", en = "What can be fitted" },
					{ ja = "その時代の最新の技術だけ。入れた対策は時代が進んでも残ります", en = "The era's newest technology only; a fitted measure stays as the years pass" }),
			} },
			{ title = { ja = "増産", en = "Output boost" }, steps = "boost", rows = {
				row({ "industry_upgrades" }, { ja = "加工産業で、貨物を消費している間", en = "At a processing industry, while it consumes its cargo" },
					{ ja = "表の割合だけ生産が増えます（バニラのブースターと同じ仕組みで、貨物が途切れると元に戻ります）", en = "Production rises by the table's share (works like a vanilla booster; back to normal when the cargo runs out)" }),
				-- res: as written while the boost's steps carry no pollution factor;
				-- once they do, view.lua fills tmpl from them ({1} the first
				-- level's factor, {2} the last level, {3} its factor)
				row({ "industry_upgrades" }, { ja = "増産すると", en = "When output is boosted",
					tmpl = { ja = "公害も増えます。生産中の公害は、レベル1で ×{1}、レベル{2}で ×{3} になります（バニラの公害の1レベル分を含む全体の倍率）。公害対策は、増えた分にも掛かります", en = "Pollution rises too: while producing, it is ×{1} at level 1 and ×{3} at level {2} (the whole factor, vanilla's one pollution level included). A fitted pollution control also applies to the increase" } },
					{ ja = "公害も増えます。生産中の公害は、レベル1で ×1.75、レベル7で ×12 になります（バニラの公害の1レベル分を含む全体の倍率）。公害対策は、増えた分にも掛かります", en = "Pollution rises too: while producing, it is ×1.75 at level 1 and ×12 at level 7 (the whole factor, vanilla's one pollution level included). A fitted pollution control also applies to the increase" }),
				-- U6 (D-20261120-26 item 8, raw_boost.lua): aom-text's rows for the
				-- boost through workers and food (2026-11-20), taken from aom-text's
				-- M.u6 (food and workers both, D-20261120-26's addition of
				-- 2026-11-21), with the levels' capacities (provisional numbers,
				-- raw_boost.CAPACITY)
				row({ "industry_upgrades" }, { ja = "お金", en = "Money" },
					{ ja = "生産能力に比例（原料産業も同じ）。維持費は、増えた産物を2 km運ぶ運賃の4割", en = "It follows the capacity (at raw industries too); the upkeep is 40% of the fare of the extra output carried 2 km" }),
				row({ "industry_upgrades" }, { ja = "原料産業", en = "Raw industries" },
					{ ja = "労働者の定員が増えます。増えた分の生産は、食料（魚・肉・野菜・缶詰のうち、その産業が作らないもののどれか1つ）を消費していて、直近2年のうちに路線で着いた労働者が定員の半分に届いている間だけ効き、その間は加工産業と同じく公害も増えます。食料だけが途切れたときはバニラの労働者のボーナスだけが残り、労働者が足りないときはどちらも効きません。取引量は要りません。もともと持つバニラのブースター（炭鉱の道具など）はそのままです", en = "They take more workers. The extra output comes only while they consume food (any one of fish, meat, vegetables and canned food they do not make) and the workers arriving by line in the last two years reach half the capacity; meanwhile pollution rises too, as at a processing industry. When only the food runs out, vanilla's worker bonus is all that stays; when workers are short, neither works. No trade volume is needed. The vanilla boosters they are built with (tools at a coal mine and the like) stay as they are" }),
				row({ "industry_upgrades" }, { ja = "原料産業の定員", en = "Raw industries' capacity" },
					{ ja = "レベル1〜7で " .. table.concat(rawBoost.CAPACITY, "・") .. "人（バニラは " .. rawBoost.VANILLA_CAPACITY .. "人）",
						en = table.concat(rawBoost.CAPACITY, ", ") .. " at levels 1 to 7 (vanilla " .. rawBoost.VANILLA_CAPACITY .. ")" }),
			} },
			{ title = { ja = "在庫の増強", en = "Storage" }, rows = {
				row({ "industry_upgrades" }, { ja = "レベル1・2・3", en = "Levels 1, 2, 3" },
					{ ja = "産業の産物の在庫と加工産業の原料の在庫が +50%・+100%・+150%（原料産業のバニラのブースターの貨物の在庫は変わりません）", en = "The industry's output stocks and a processing industry's input stocks +50%, +100%, +150% (not the stock of a raw industry's vanilla booster cargo)" }),
				row({ "industry_upgrades" }, { ja = "お金", en = "Money" },
					{ ja = "貨物も取引量も要らず、設置費（そのレベルの維持費の2年分）と毎月の維持費（生産能力に比例）", en = "Neither cargo nor trade volume; a fitting cost (two years of the level's upkeep) and a monthly upkeep (following the capacity)" }),
			} },
			{ title = { ja = "取引量（増産のレベル）", en = "Trade volume (the boost's levels)" }, rows = {
				row({ "industry_upgrades" }, { ja = "その産業から運び出した産物・製品の個数", en = "The items carried away from the industry" },
					{ ja = "貯めた分で、1レベルずつ上げられます", en = "Saved up, they buy a level at a time" }),
				row({ "industry_upgrades" }, { ja = "必要取引量", en = "The required trade volume" },
					{ ja = "レベルが上がるほど多くなります。次のレベルに要る量は、産業の窓のカードに出ます", en = "It grows with each level; the card in the industry window shows what the next level needs" }),
				row({ "industry_upgrades" }, { ja = "レベルを上げる", en = "Going up a level" },
					{ ja = "取引量を使います。下げても戻りません", en = "Spends the volume, which a level down does not give back" }),
				row({ "industry_upgrades" }, { ja = "数えないもの", en = "Not counted" },
					{ ja = "増産の貨物と、増産で増えた分", en = "The boost's cargo and the output it adds" }),
				row({ "industry_upgrades" }, { ja = "取引量のたまり方", en = "How the volume builds up" },
					{ ja = "必要取引量（次のレベルに要る量）まで。次のレベルが出る年まではたまりません。上げた後の取引で次の分をためます", en = "Up to the required volume (what the next level needs), and only once the next level is out; the trade after a level up saves for the next" }),
			} },
			{ title = { ja = "緑化", en = "Greenify" }, rows = {
				row({ "greenify_off" }, { ja = "会社報酬「産業の緑化」（許可1つで公害を80%永続削減）", en = "The company reward \"industry greenify\" (one permit cuts pollution by 80% for good)" },
					{ ja = "なくします", en = "Gone" }),
				row({ "greenify_off" }, { ja = "公害の係数がオン", en = "Pollution factors on" },
					{ ja = "こちらがオフでも、緑化のツールは隠れます", en = "The greenify tool is hidden even with this off" }),
				row({ "emission_factors" }, { ja = "産業の公害・騒音", en = "Industries' pollution and noise" },
					{ ja = "バニラの計算 × MOD の係数（係数は公害対策が決め、対策のない産業は1）", en = "The vanilla values x the mod's factors (set by pollution control; 1 without it)" }),
				row({ "emission_factors" }, { ja = "緑化済みの産業", en = "Greenified industries" },
					{ ja = "バニラの緑化の効果は使わないので、元の公害に戻ります。緑化のツールも隠れます", en = "The vanilla greenify effect is not used, so they pollute as before; the greenify tool is hidden too" }),
			} },
		},
		live = "pollution",
		hints = {
			{ needs = { "exposure_pollution_rating" }, ja = "感度が上がる10年は時代紹介に出ます。上がったら、産業の窓から最新の公害対策を入れます。", en = "The era introductions announce each rise of the sensitivity; then fit the newest measure from the industry window." },
			{ needs = { "vehicle_emissions" }, ja = "町の中を通すなら電化します。古いバラ積み貨車の積み下ろしは町から離します。", en = "Through town, electrify. Load old open wagons away from town." },
			{ needs = { "clean_maintenance" }, ja = "1970年からは、メンテナンス設備を町の中に置くなら、緑の葉のバッジが付いた低公害型を建てて、高い維持費を払います。", en = "From 1970, to place a maintenance building in town, build the clean one, marked with a green leaf, and pay its higher upkeep." },
			{ needs = { "clean_depot" }, ja = "1970年からは、車庫を町の中に置くなら、緑の葉のバッジが付いた低公害型を建てて、高い維持費を払います。", en = "From 1970, to place a depot in town, build the clean one, marked with a green leaf, and pay its higher upkeep." },
			{ needs = { "industry_closure" }, ja = "町のそばの産業で困ったら、産業の窓の「閉鎖する」で閉鎖し、必要なら建設メニューのパーク（トロフィー）の「資源調査」（原料の産業）か「産業の誘致」（加工の産業）で別の場所に誘致します。クールダウンの間は誘致できず、地図のツールチップに残りの年月が出るので、場所はよく選んでください。", en = "When an industry next to a town is a problem, close it with \"Close\" in its window and, if needed, attract one elsewhere from the build menu under \"Perks\": \"Prospecting\" for a raw industry, \"Industry attraction\" for a processing works. During the cooldown no attraction is possible and the map's tooltip shows the time left, so choose the spot with care." },
			{ needs = { "industry_upgrades" }, ja = "公害対策は産業の窓の「公害対策」のカード、増産は「増産」、在庫の増強は「在庫の増強」のカードで入れます。増産のカードに、貯めた取引量と次のレベルに要る量が出ます。", en = "Pollution control is on the industry window's \"Pollution control\" card, the boost on its \"Output boost\" card and storage on its \"Storage\" card; the boost's card shows the trade volume saved and what the next level needs." },
			{ needs = { "industry_upgrades" }, ja = "バニラの産業の窓では、公害対策が貨物を消費している間「ブースト中」と出ます（生産が約1%増えます）。", en = "While a measure consumes its cargo, the vanilla industry window shows the industry as boosted (production about 1% higher)." },
			{ needs = { "emission_factors" }, ja = "バニラの産業の窓などは緑化のアイコンを出し続けることがありますが、公害は元の値です。", en = "The vanilla industry window and others may still show the greenify icon, but the pollution is back to its old value." },
		},
		-- trade_record is not listed: it only records, and this window shows
		-- no per-industry values (D-20261117-19 J-10)
		features = {
			{ id = "exposure_pollution_rating" }, { id = "clean_maintenance" }, { id = "vehicle_emissions" },
			{ id = "station_emissions" }, { id = "cleaning_plant_off" },
			{ id = "clean_depot" },
			{ id = "industry_auto_extend_off" }, { id = "industry_closure" }, { id = "prospecting_off" }, { id = "greenify_off" },
			{ id = "industry_upgrades" }, { id = "emission_factors" },
		},
	},
	{
		key = "growth",
		title = { ja = "町の成長", en = "Town growth" },
		-- G-W1 says the vanilla delay and waiting ratings stay: the old second
		-- paragraph that said it again is gone (D-20261117-24, the plan's G-W2)
		background = {
			{ sub = { ja = "速さで育つ町", en = "Towns that grow with speed" } },
			{ bg = "G-W1" },
			{ sub = { ja = "人口ではなく貨物で育つ", en = "Growth by cargo, not population" } },
			{ bg = "G-B1", needs = { "prosperity_xp" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			{ title = { ja = "町の育ち方（バニラ）", en = "How towns grow (vanilla)" }, rows = {
				row(nil, { ja = "町の権限", en = "A town's authority" },
					{ ja = "6つの評価のうち最も低いもの。どれか1つが「とても悪い」だと成長が止まります", en = "The lowest of six ratings; one \"very poor\" rating stops its growth" }),
				row(nil, { ja = "成長", en = "Growth" },
					{ ja = "権限 × 届けた貨物と旅客（供給）", en = "The authority x what is delivered (cargo and passengers, the supply)" }),
			} },
			{ title = { ja = "この MOD で加わるもの", en = "What this mod adds" }, rows = {
				row({ "late_level_demands" }, { ja = "Lv12 以降の町", en = "Towns of level 12 and up" },
					{ ja = "一定のレベルごと（初期設定は2レベルごと）に、需要の種類が1種ずつ増えます（バニラは Lv11 で止まります）", en = "Gain a demand type every few levels (every 2 by default); vanilla stops at level 11" }),
				row({ "late_level_demands" }, { ja = "需要が増えなくなるとき", en = "When the demands stop" },
					{ ja = "気候の貨物の種類が尽きたとき、または設定「止めるレベル」", en = "When the climate's cargo types run out, or at the \"Last level\" setting" }),
				row({ "prosperity_xp" }, { ja = "Lv12 以上の町で、需要している貨物のうち安定して届く種類（3か月続けて毎月届き、平均で需要の半分以上）が多い", en = "Towns of level 12 and up with more of their demanded cargo types delivered steadily (every month for 3 months, on average at least half the demand)" },
					{ ja = "公共交通の到着の経験値が増えます（全種類で ×1.5、届いている割合に比例。月1回）", en = "Transit arrivals give more experience (x1.5 with all of them, in proportion; monthly)" }),
				row({ "prosperity_xp" }, { ja = "速達性と豊かさが両方最大", en = "Speed and prosperity both at their best" },
					{ ja = "経験値 ×2.0（足し算。速達性の機能がオフでも豊かさは有効です）", en = "Experience x2.0 (they add up; prosperity works with the speed feature off too)" }),
				row({ "prosperity_xp" }, { ja = "貨物の配達の経験値", en = "Cargo delivery experience" },
					{ ja = "掛かりません", en = "Not scaled" }),
				row({ "passenger_speed_xp" }, { ja = "速達性", en = "Fast trips" },
					{ ja = "旅客の経験値が増えます（「期待速度と速達性」のタブ）", en = "Add passenger experience (see the expected speed tab)" }),
				row({ "exposure_pollution_rating" }, { ja = "公害の評価", en = "The pollution rating" },
					{ ja = "住民の感度が時代と文化圏で上がります（「公害と産業」のタブ）", en = "Residents' sensitivity rises with era and cultural region (see the pollution tab)" }),
			} },
			{ title = { ja = "生鮮貨物", en = "Perishable cargo" }, rows = {
				-- the cargo itself in the row after (this game's, read from it)
				row({ "cargo_freshness" }, { ja = "足の早い生鮮貨物（期限の短い品目）が町の建物に届く", en = "Perishable cargo (goods with a short deadline) delivered to a town building",
					-- the threshold as a number: in the tooltip
					tip = { ja = "期限が1286秒以下の貨物を生鮮貨物として扱います（ほかの MOD の貨物も同じ基準）。", en = "Cargo with a deadline of 1286 s or less counts as perishable (other mods' cargo by the same rule)." } },
					{ ja = "車両に積まれてからの期限の残りが多いほど、その1個の割増運賃と町の経験値が増えます（初期設定では残り50%以上で最大 ×1.3、残り0%で ×1.0、その間は直線）", en = "Earns a surcharge and extra town experience the more of its deadline is left since loading (by default up to x1.3 with half or more left, x1.0 with none left, a straight line between)" }),
				-- res: this game's perishable cargo as icons and names (view.lua freshChips)
				row({ "cargo_freshness" }, { ja = "このゲームの生鮮貨物", en = "Perishable cargo in this game" }, nil, nil, "fresh"),
				row({ "cargo_freshness" }, { ja = "期限切れ（積まれてから期限を過ぎたもの）", en = "Late items (past the deadline since loading)" },
					{ ja = "×1.0。ペナルティはありません", en = "x1.0, no penalty" }),
				row({ "cargo_freshness" }, { ja = "数える個数", en = "How many count" },
					{ ja = "町・品目ごとに、その月の需要の量まで", en = "Up to the month's demand per town and cargo type" }),
				row({ "cargo_freshness" }, { ja = "割増の決め方", en = "What sets it" },
					{ ja = "期限の残りだけ（車両に積まれた時刻から数え、駅で待った時間は数えません）。距離と速さは使わず、バニラの供給の評価は変えません", en = "The deadline left only (counted from loading; waiting at the station does not count); distance and speed play no part, and vanilla's supply rating is unchanged" }),
				row({ "cargo_freshness" }, { ja = "産業への配送・穀物", en = "Deliveries to industries, grain" },
					{ ja = "付きません（穀物はバニラでは町の需要にならないため）", en = "Earn nothing (vanilla towns never demand grain)" }),
				row({ "cargo_freshness" }, { ja = "バニラで期限が切れた貨物", en = "A late item in vanilla" },
					{ ja = "届き、運賃も経験値も変わりません（町の「配達」の評価を下げます）", en = "Is still delivered and pays and counts the same (it lowers the town's delivery rating)" }),
			} },
		},
		rules = "ratings",
		live = "growth",
		hints = {
			{ needs = { "prosperity_xp" }, ja = "町の窓に、安定して届いている種類の数と、まだ届いていない貨物が出ます。", en = "The town window shows how many types arrive steadily and which do not yet." },
		},
		features = {
			{ id = "exposure_pollution_rating" }, { id = "late_level_demands" }, { id = "passenger_speed_xp" },
			{ id = "prosperity_xp" }, { id = "cargo_freshness" },
		},
	},
	{
		key = "economy",
		title = { ja = "経済", en = "Economy" },
		-- the order and the three shown first (tabs.BG_SHOWN) are 0c's
		-- (aom_window_text_proposals_20261117.md A3): the tab's core first,
		-- money losing its value and wages outgrowing prices
		background = {
			{ sub = { ja = "インフレと人件費", en = "Inflation and wages" } },
			{ bg = "E-B7", needs = { "price_index", "rank_fare_off" } },
			{ bg = "E-B1", needs = { "price_index" } },
			{ bg = "E-B2", needs = { "price_index" } },
			{ sub = { ja = "運賃", en = "Fares" } },
			{
				needs = { "express_fare" },
				ja = "バニラの運賃は乗った距離で決まり、速さは関係ありません。速い車両や線路は高くつくので、鉄道を速くするほど収益が悪くなりがちでした。",
				en = "Vanilla fares follow the distance ridden, not the speed. Fast vehicles and track cost more, so speeding up a railway tended to hurt its profits.",
			},
			{ bg = "E-B6", needs = { "express_fare" } },
			{ bg = "E-B3", needs = { "city_flat_fare" } },
			{ sub = { ja = "車両の経年劣化", en = "Vehicle ageing" } },
			{ bg = "E-B4", needs = { "vehicle_aging", "vehicle_lifespans" } },
			{ sub = { ja = "公共交通への補助", en = "Public transport subsidy" } },
			{ bg = "E-B5", needs = { "transit_subsidy" } },
			-- the ship rework's paragraph (aom-text's draft E-B8, placed in
			-- economy for now: running cost per unit carried; aom-ui decides
			-- whether ships get a tab of their own)
			{ sub = { ja = "船と港", en = "Ships and ports" } },
			{ bg = "E-B8", needs = { "ship_rework" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			{ title = { ja = "運賃", en = "Fares" }, rows = {
				row({ "rank_fare_off" }, { ja = "会社のランクが上がる", en = "The company rank rises" },
					{ ja = "運賃は下がりません（ランクによる運賃の補正をなくします）", en = "Fares do not fall (the rank-based fare correction is gone)" }),
				row({ "city_flat_fare" }, { ja = "最低距離（{1}）までの乗車", en = "A ride up to the minimum distance ({1})" },
					{ ja = "一律の額", en = "One flat amount" }, { "city_flat_fare", "min_distance" }),
				row({ "city_flat_fare" }, { ja = "それより長い乗車", en = "A longer ride" },
					{ ja = "バニラと同じ距離比例。初乗りはありません", en = "Vanilla's distance price, with no boarding charge" }),
				row({ "city_flat_fare" }, { ja = "乗り換え", en = "A change" },
					{ ja = "乗り換えるたびに払います。額は物価指数に連動", en = "Paid again on every change; the amount follows the price index" }),
				row({ "express_fare" }, { ja = "路線ごとに毎月", en = "Every month, per line" },
					{ ja = "停車込みの平均速度（停留所間の直線距離の合計 ÷ 停車を含む1周の時間。鉄道でいう表定速度）を、基準（その時代の自家用車の速さ × 係数 {1}。自家用車がまだ遅い時代は下限の特急 50 km/h・急行 40 km/h）と比べます", en = "Its average speed with stops (the straight-line length between its stops over a lap with stops; what railways call the scheduled speed) is compared with the threshold (the era's car speed x a factor of {1}; while cars are still slow, a floor of limited express 50 km/h, express 40 km/h)" }, { "express_fare", "coef" }),
				row({ "express_fare" }, { ja = "停車込みの平均速度が基準の0.8倍以上", en = "At 0.8 of the threshold" },
					{ ja = "「急行」 運賃 +15%", en = "An express: fares +15%" }),
				row({ "express_fare" }, { ja = "停車込みの平均速度が基準以上", en = "At the threshold" },
					{ ja = "「特急」 運賃 +30%〜+60%（下の「特急の率」）", en = "A limited express: fares +30% to +60% (see \"The limited express's rate\")" }),
				row({ "express_fare" }, { ja = "特急の率", en = "The limited express's rate" },
					{ ja = "その時代の自家用車の速さで決まります。65 km/h 未満 +30%、85 km/h 未満 +40%、100 km/h 未満 +50%、100 km/h 以上 +60%（係数では変わりません）", en = "Follows the era's car speed: under 65 km/h +30%, under 85 km/h +40%, under 100 km/h +50%, 100 km/h and over +60% (the factor does not change it)" }),
				row({ "express_fare" }, { ja = "停車込みの平均速度が 150 km/h 以上（1981年から）", en = "At 150 km/h or more (from 1981)" },
					{ ja = "「超特急」 運賃 +100%。ライトレールを除く鉄道の路線だけで、基準は時代や文化圏、係数で変わりません", en = "A super express: fares +100%. Railway lines without light rail only; the threshold does not change with the era, the cultural region or the factor" }),
				row({ "express_fare" }, { ja = "割増", en = "The surcharge" },
					{ ja = "乗客全員の運賃に、最低距離運賃と物価指数の上から掛かります", en = "On every passenger's fare, on top of the minimum-distance fare and the price index" }),
				row({ "express_fare" }, { ja = "対象の路線", en = "Lines rated" },
					{ ja = "初期設定は鉄道（地下鉄を含み、ライトレールが含まれる路線を除く）だけ。設定「対象の路線」で、トラム・バスや船・飛行機にも広げられます（超特急はライトレールを除く鉄道の路線だけ）", en = "Railways only by default (metro included, lines with light rail not); the \"Lines rated\" setting adds trams and buses, or ships and planes (the super express stays railway lines without light rail)" }),
				row({ "express_fare" }, { ja = "基準", en = "The threshold" },
					{ ja = "自家用車の普及に合わせて10年ごとに変わります（文化圏で時期がずれます）。自家用車がまだ遅い時代は、下限の特急 50 km/h・急行 40 km/h", en = "Changes by decade as cars spread (at different times in each cultural region); while cars are still slow, a floor of limited express 50 km/h, express 40 km/h" }),
				row({ "cargo_freshness" }, { ja = "期限の短い生鮮貨物を、積まれてから期限の残りが多いうちに町へ届ける", en = "Perishable cargo delivered to a town with much of its deadline left since loading" },
					{ ja = "その1個の運賃が増えます（最大{1}。町・品目ごとに月の需要の量まで。距離比例のバニラの運賃の上から、物価指数と一緒に掛かります。「町の成長」のタブ）", en = "That item pays more (up to {1}; up to the month's demand per town and cargo type; on top of vanilla's distance price, together with the price index; see the town growth tab)" }, { "cargo_freshness", "fare_max" }),
			} },
			{ title = { ja = "物価指数", en = "Price index" }, rows = {
				row({ "price_index" }, { ja = "物価指数（インフレ「普通」で年1.5%、1900年 = 1、2020年に約6倍）", en = "The price index (1.5% a year at \"Normal\" inflation, 1 in 1900, about 6 in 2020)" },
					{ ja = "運賃・貨物の収入、建物の建設費・維持費、線路・道路・信号の維持費、車両の運行費・整備費に掛かります", en = "Applies to fares and freight income, building cost and upkeep, track, road and signal upkeep, and vehicle running and maintenance costs" }),
				row({ "price_index" }, { ja = "線路・道路・信号の維持費", en = "Track, road and signal upkeep" },
					{ ja = "毎月、バニラの額との差額を請求します", en = "The difference to vanilla's amount is billed monthly" }),
				row({ "price_index" }, { ja = "車両の購入価格・運行費・整備費と売却額", en = "Vehicle prices, running and maintenance costs, and sale prices" },
					{ ja = "物価指数に合わせて上がります（古い車両も、値上がりした分だけ高く売れます）。運行費は、購入画面と車両の窓に出る額のとおりに払います", en = "Rise with the price index (an old vehicle also sells for more as prices rise); the running cost shown when buying and in the vehicle window is what is charged" }),
				row({ "price_index" }, { ja = "線路・道路（橋・トンネル・踏切・地形工事を含む）の建設", en = "Building tracks and roads (bridges, tunnels, level crossings and terrain work included)" },
					{ ja = "建設の直後に、バニラの建設費との差額を請求します", en = "The difference to vanilla's construction cost is billed right after the build" }),
				row({ "price_index" }, { ja = "駅など建物を含む建設、建物を撤去する建設", en = "A build with buildings in it, such as a station, or one that removes buildings" },
					{ ja = "建物の側で上がるので、差額は請求しません", en = "Rises on the building side, so no difference is billed" }),
			} },
			{ title = { ja = "乗務員の固定費（人件費指数）", en = "Crew cost (wage index)" }, rows = {
				row({ "price_index" }, { ja = "車両1台ごと", en = "Each vehicle" },
					{ ja = "毎月、年{1} × 人件費指数（インフレ「普通」で年2.5%）を請求します", en = "Pays {1} a year x the wage index (2.5% a year at \"Normal\" inflation), billed monthly" }, { "price_index", "fixed_cost" }),
			} },
			{ title = { ja = "インフレの設定", en = "The inflation setting" }, rows = {
				-- 0c's split of the core's explanation into two rows (18)
				row({ "price_index" }, { ja = "バニラのゲームプレイ設定「インフレ」", en = "Vanilla's gameplay setting \"Inflation\"" },
					{ ja = "この MOD では、物価と賃金の上がる速さとして使います（バニラのランクによる運賃の減額は、この MOD が止めています）", en = "This mod uses it as the speed at which prices and wages rise (it stops vanilla's rank-based fare cut)" }),
				row({ "price_index" }, { ja = "設定の場所", en = "Where it is set" },
					{ ja = "ゲームプレイ設定の「経済」の欄。難易度を選ぶと、それに合わせて決まります", en = "Under Economy in the gameplay settings; choosing a difficulty sets it too" }),
				row({ "price_index" }, { ja = "インフレ「なし」", en = "Inflation \"None\"" },
					{ ja = "物価も賃金も上がりません。ほかの設定は、下の表の伸びが物価指数と人件費指数の両方に同じ割合で効きます", en = "Neither prices nor wages rise; the other levels' growth in the table below applies to both indices alike" }),
				row({ "price_index" }, { ja = "セーブの途中で設定を変える", en = "The setting is changed in a running save" },
					{ ja = priceIndex.CHANGE_NOTE.ja, en = priceIndex.CHANGE_NOTE.en }),
				row({ "rank_fare_off" }, { ja = "ランクによる運賃補正の機能をオフにする", en = "The rank fare feature is off" },
					{ ja = "バニラは補正の強さもこの設定で決めるので、設定はバニラの補正と、この MOD の物価と賃金の伸びの両方に効きます", en = "Vanilla also sets its correction's strength with this setting, so it then drives both vanilla's correction and this mod's growth of prices and wages" }),
			} },
			{ title = { ja = "車両の経年劣化と耐用年数", en = "Vehicle ageing and lifespans" }, rows = {
				row({ "vehicle_aging" }, { ja = "耐用年数を過ぎた車両の運行費", en = "Running cost past the lifespan" },
					{ ja = "約10年（設定）かけて、最大{1}まで上がります（購入画面に出る運行費に対して。差額を毎月請求）", en = "Rises over about 10 years (a setting) to at most {1} (against the running cost shown when buying; the difference billed monthly)" }, { "vehicle_aging", "maintenance" }),
				row({ "vehicle_aging" }, { ja = "耐用年数を過ぎた車両の騒音と公害", en = "Noise and pollution past the lifespan" },
					{ ja = "約10年かけて、最大 +50%（初期設定）まで増えます", en = "Grow over about 10 years to at most +50% (default)" }),
				row({ "vehicle_aging" }, { ja = "耐用年数まで", en = "Before the lifespan" },
					{ ja = "何も変わりません。速さはいつも変わりません", en = "Nothing changes; speed never changes" }),
				row({ "vehicle_aging" }, { ja = "買い替える", en = "Replacing the vehicle" },
					{ ja = "元に戻ります", en = "Resets it" }),
				row({ "vehicle_lifespans" }, { ja = "鉄道の車両（機関車・電車・気動車・客車・貨車）", en = "Rail vehicles (locomotives, multiple units, coaches and wagons)" },
					{ ja = "耐用年数 {1}", en = "A lifespan of {1}" }, { "vehicle_lifespans", "rail_years" }),
				row({ "vehicle_lifespans" }, { ja = "船・飛行機・バスとトラック", en = "Ships, planes, buses and trucks" },
					{ ja = "30年・25年・15年", en = "30, 25 and 15 years" }),
				row({ "vehicle_lifespans" }, { ja = "トラム", en = "Trams" },
					{ ja = "耐用年数は、バニラの値を使います", en = "Use vanilla's lifespans" }),
				row({ "vehicle_lifespans" }, { ja = "バニラの値の方が長い車両", en = "Vehicles with a longer vanilla lifespan" },
					{ ja = "バニラの値を使います", en = "Keep vanilla's" }),
				row({ "vehicle_lifespans" }, { ja = "経年劣化", en = "Ageing" },
					{ ja = "この耐用年数を過ぎてから始まります", en = "Starts once this lifespan is over" }),
			} },
			{ title = { ja = "公共交通への補助", en = "Public transport subsidy" }, rows = {
				row({ "transit_subsidy" }, { ja = "旅客を運ぶ路線（バス・トラム・旅客列車・旅客船・旅客機）の車両の費用", en = "What the vehicles of passenger lines (buses, trams, passenger trains, ships and planes) cost" },
					{ ja = "一部を毎月、補助金として払い戻します。貨物は対象外", en = "A share comes back every month as a subsidy; freight gets none" }),
				row({ "transit_subsidy" }, { ja = "対象の費用", en = "The costs it covers" },
					{ ja = "車両の運行費・整備費（物価指数で上がった分を含む）と、乗務員の固定費・経年劣化の上乗せ", en = "Vehicles' running and maintenance costs (with what the price index adds) plus the crew cost and ageing surcharge" }),
				row({ "transit_subsidy" }, { ja = "割合", en = "The share" },
					{ ja = "文化圏と年代の表 × 設定の倍率（{1}）。欧州は1960年代10%・1970年代25%・1980年代から40%、北米は1970年代から20%、日本は1970年代から5%、それより前は0%", en = "A table by cultural region and decade x the setting's factor ({1}): Europe 10% in the 1960s, 25% in the 1970s, 40% from the 1980s; North America 20% from the 1970s; Japan 5% from the 1970s; 0% before" }, { "transit_subsidy", "mult" }),
			} },
		},
		rules = "inflation",
		rulesGroup = 4,
		live = "economy",
		hints = {
			{ needs = { "express_fare" }, ja = "路線の窓に、停車込みの平均速度・基準・あと何 km/h で認定されるか・割増率が出ます。基準と特急の率の変化は時代紹介で知らせます。", en = "The line window shows the average speed with stops, the thresholds, how many km/h are missing and the surcharge; the era introductions announce new thresholds and rates." },
			{ needs = { "price_index" }, ja = "建設前のプレビューの費用はバニラの額です（建てた後に差額が来ます）。", en = "The preview before building shows vanilla's cost (the difference comes after the build)." },
			{ needs = { "vehicle_aging" }, ja = "車両の窓に「耐用年数を過ぎています」と今の倍率が出ます。", en = "The vehicle window shows \"Past its lifespan\" with the scales now." },
			{ needs = { "transit_subsidy" }, ja = "補助は財務の「補助金」の行に入ります（バニラの補助金は変わりません）。割合が変わる10年は時代紹介に出ます。", en = "The subsidy shows in the finance window's subsidy row (vanilla's subsidies are unchanged); a decade where the share changes says so in its era introduction." },
			-- the bills and the subsidy are journal entries per carrier
			-- (price_index/bill.lua, transit_subsidy.lua): vanilla's line
			-- window and per-line balances (UI Overhaul's line manager among
			-- them) never see them
			{ needs = { "price_index", "vehicle_aging", "transit_subsidy" }, ja = "この MOD の上乗せの費用と補助金は、輸送手段別に記帳します。路線ごとの収支には入りません（財務の画面には入ります）。", en = "This mod's added costs and its subsidy are booked per transport mode, so they are not in a line's balance (they are in the finance window)." },
		},
		features = {
			{ id = "price_index" }, { id = "city_flat_fare" }, { id = "express_fare" }, { id = "cargo_freshness" },
			{ id = "rank_fare_off" }, { id = "vehicle_aging" }, { id = "vehicle_lifespans" }, { id = "transit_subsidy" },
			{ id = "ship_rework" },
		},
	},
	{
		key = "era",
		title = { ja = "時代と文化圏", en = "Era & region" },
		background = {
			{ sub = { ja = "移り変わる当たり前", en = "Changing norms" } },
			{
				ja = "1900年から2030年代までの間に、人の暮らしと交通の当たり前は大きく変わります。",
				en = "Between 1900 and the 2030s, everyday life and what counts as normal transport change a lot.",
			},
			{ bg = "R-B1", needs = { "era_and_region" } },
			{ sub = { ja = "時代紹介", en = "Era introductions" } },
			{ bg = "R-B2", needs = { "era_and_region" } },
		},
		rulesTitle = { ja = "この MOD での決まり", en = "The rules in this mod" },
		groups = {
			{ rows = {
				row({ "era_and_region" }, { ja = "セーブの始め", en = "When the save starts" },
					{ ja = "文化圏（欧州・北米・日本）が決まって記録されます。勝手には変わりません", en = "The cultural region (Europe, North America, Japan) is decided and recorded; it does not change by itself" }),
				row({ "era_and_region" }, { ja = "設定で途中から文化圏を変える", en = "The cultural region is changed in the settings mid-game" },
					{ ja = "期待速度は次の月から新しい文化圏の値。公害の評価は5年かけて新しい文化圏へ移ります", en = "The expected speed takes the new cultural region's values from the next month; the pollution rating moves over to it over 5 years" }),
				row({ "era_and_region" }, { ja = "新しい年代になる", en = "A new decade begins" },
					{ ja = "その年代の時代紹介が開きます（設定「時代紹介の出し方」）", en = "Its era introduction opens (setting \"Era introductions\")" }),
				row({ "passenger_speed_xp" }, { ja = "期待速度", en = "The expected speed" },
					{ ja = "10年ごとに変わり、上がる時期は文化圏でずれます（表は「期待速度と速達性」のタブ）", en = "Changes every decade, at different times in each cultural region (the table is on the expected speed tab)" }),
				row({ "exposure_pollution_rating" }, { ja = "住民の公害の感度", en = "Residents' pollution sensitivity" },
					{ ja = "10年単位で上がり、上がる時期は文化圏でずれます（「公害と産業」のタブ）", en = "Rises by decades, at different times in each cultural region (see the pollution tab)" }),
			} },
		},
		rules = "regions",
		live = "era",
		features = { { id = "era_and_region" } },
	},
}

-- the rows of the growth tab's ratings table (rules = "ratings"): what
-- lowers each of the six ratings in vanilla (keys as view.RATINGS), and
-- what this mod does to it: only the pollution rating, while
-- exposure_pollution_rating is on; "—" for the others (J-13: the tab does
-- not say "unchanged" in words)
M.RATING_LOWERS = {
	urban_care = { ja = "町の幹線を断つ・建物を撤去する", en = "Cutting the town's main roads, removing buildings" },
	traffic_congestion = { ja = "町の道路の渋滞", en = "Congested town roads" },
	people_happiness = { ja = "遅れと、駅での2分を超える待ち", en = "Delays and waits over two minutes at stops" },
	cargo_delivery = { ja = "期限に遅れた貨物の割合", en = "The share of cargo delivered late" },
	noise = { ja = "町の騒音", en = "The town's noise" },
	pollution = { ja = "町の公害", en = "The town's pollution" },
}
M.RATING_MOD = {
	pollution = { needs = "exposure_pollution_rating", ja = "感度が時代と文化圏で上がる", en = "Sensitivity rises with era and cultural region" },
}

-- the rows of the era tab's table (rules = "regions"): what the cultural
-- region changes, each with the feature it is about (in the index)
M.REGION_ROWS = {
	{ needs = "passenger_speed_xp", what = { ja = "期待速度", en = "Expected speed" },
		diff = { ja = "上がる時期が 北米 → 欧州 → 日本。最後は同じ値", en = "Rises first in North America, then Europe, then Japan; the same values in the end" } },
	{ needs = "exposure_pollution_rating", what = { ja = "住民の公害の感度", en = "Pollution sensitivity" },
		diff = { ja = "100%に届くのが 欧州 2010年代、北米・日本 2000年代", en = "Reaches 100% in the 2010s in Europe, the 2000s in North America and Japan" } },
	{ needs = "vehicle_emissions", what = { ja = "道路の内燃機関の車両の排ガス", en = "Road combustion vehicles' exhaust" },
		diff = { ja = "減る年代（1990・2000・2010年代）が、北米・日本は10年早い", en = "Falls (1990s, 2000s, 2010s) ten years earlier in North America and Japan" } },
	{ needs = "express_fare", what = { ja = "特急料金の基準と特急の率（自家用車の速さ。遅い時代は下限）", en = "Express fare threshold and limited express rate (the car speed; a floor while cars are slow)" },
		diff = { ja = "上がる時期が文化圏でずれる", en = "Rises at different times in each cultural region" } },
	{ needs = "transit_subsidy", what = { ja = "公共交通への補助", en = "Public transport subsidy" },
		diff = { ja = "割合と時期（欧州が厚く、北米・日本は少なめ）", en = "Share and timing (more in Europe, less in North America and Japan)" } },
}

-- The welcome tab ("Getting started"), first in the window and the one it
-- opens on by itself once per save (aom_window.lua). Pages of paragraphs,
-- turned with Next / Back. Unlike the rule tabs, which list an off feature
-- with its state, a paragraph here tells what this game does, so one with
-- needs is shown only while one of those features is on; a page left with
-- no paragraph is dropped. A paragraph is { ja, en } (item: shown as a
-- bullet line), { bg = <id> } (an approved background paragraph,
-- backgrounds.lua) or { cond, res } (a rule line: condition -> result).
M.INTRO = {
	key = "intro",
	title = { ja = "はじめに", en = "Getting started" },
	pages = {
		{
			heading = { ja = "モビリティの時代へようこそ", en = "Welcome to Age of Mobility" },
			paras = {
				{ bg = "I-B1" },
				{
					ja = "この MOD は、1900〜2030年代の交通・町・公害・経済の仕組みを作り直します。",
					en = "This mod reworks transport, towns, pollution and the economy from 1900 to the 2030s.",
				},
				{
					ja = "このページは最初の1回だけ自動で開きます。「次へ」で、バニラとの違いと、どこを見ればよいかを短く紹介します。",
					en = "This page opens by itself only once. \"Next\" gives a short tour of what differs from vanilla and where to look.",
				},
			},
		},
		{
			heading = { ja = "基本の考え方", en = "The main ideas" },
			paras = {
				{
					needs = { "passenger_speed_xp" },
					cond = { ja = "ほかの町から公共交通で、家から目的地まで期待より速く着く町", en = "Towns that residents from other towns reach by public transport faster than expected (home to destination)" },
					res = { ja = "旅客の経験値が増えます。期待速度は欧州・北米・日本（文化圏）と時代で決まり、自家用車が庶民に広まる時期に合わせて上がります（「期待速度と速達性」）", en = "Gain more passenger experience. The expected speed depends on the era and on Europe, North America or Japan (cultural region), and rises as private cars spread to ordinary people (\"Expected speed\")" },
				},
				{
					needs = { "exposure_pollution_rating" },
					cond = { ja = "町の公害の評価", en = "A town's pollution rating" },
					res = { ja = "バニラと同じく町の範囲の公害の総量で決まり、住民の感度が時代と文化圏で上がります（「公害と産業」）", en = "Follows the total pollution over the town's area, as in vanilla; residents' sensitivity rises with era and cultural region (\"Pollution and industry\")" },
				},
				{
					needs = { "industry_auto_extend_off" },
					cond = { ja = "産業", en = "Industries" },
					-- true at each of the four speeds: the paragraph only knows the switch
					res = { ja = "運び出すほど自動で大きくなり（その速さは設定で選べます。初期設定はバニラと同じ）、増産と在庫の増強でさらに育てられます（「公害と産業」）", en = "Grow by themselves the more you ship (how fast is a setting, the same as vanilla by default), and further through the output boost and storage (\"Pollution and industry\")" },
				},
				{
					needs = { "late_level_demands" },
					cond = { ja = "Lv12 以降の町", en = "Towns past level 11" },
					res = { ja = "数レベルごとに需要の種類が増えます。バニラでは Lv11 で止まります（「町の成長」）", en = "Keep gaining demand types every few levels, where vanilla stops at level 11 (\"Town growth\")" },
				},
				{
					needs = { "era_and_region" },
					cond = { ja = "セーブの始め", en = "When a save starts" },
					res = { ja = "欧州・北米・日本のどれか（文化圏）が決まり、記録されます（「時代と文化圏」）", en = "It gets a cultural region (Europe, North America, Japan), recorded in the save (\"Era & region\")" },
				},
				{
					needs = { "era_and_region" },
					cond = { ja = "新しい年代になる", en = "A new decade begins" },
					res = { ja = "その年代の紹介が専用のポップアップで開きます。これまでの年代は「時代と文化圏」のタブの年代のボタンで開き直せます。自動で出すか（ポップアップ・通知）は、時代と文化圏の設定で選べます", en = "Its introduction opens in a pop-up of its own; the decade buttons on the era tab open the earlier ones again. Whether a new decade shows its own (pop-up, notification) is set in Era and cultural region" },
				},
			},
		},
		{
			heading = { ja = "どこを見ればよいか", en = "Where to look" },
			paras = {
				{
					item = true,
					ja = "画面左上の AoM ボタンで、このウィンドウをいつでも開けます。",
					en = "The AoM button at the top left opens this window at any time.",
				},
				{
					item = true,
					ja = "各タブで、なぜそうしたか（背景）、ルール、今のゲームでの値（町ごとの値など）、ヒントが見られます。",
					en = "Each tab tells why (the background), the rules, values of the running game (per town, among others) and hints.",
				},
				{
					item = true,
					ja = "機能は、この MOD の設定で1つずつオン／オフできます。各タブの最後に、機能ごとのオン／オフが出ます。",
					en = "Each feature can be turned on or off in this mod's settings; each tab ends with its features and which are on.",
				},
				-- the About page, the AoM tag's tab (about.lua, D-20261118-22);
				-- last, so the keys of the items above stay
				{ item = true, ja = about.introLine.ja, en = about.introLine.en },
				-- the rule hints' switch at the bottom (D-20261122-07, the UI
				-- spec's 2A); its texts are the hints' (hints.lua M.TEXTS)
				{ check = "hints" },
			},
		},
	},
}

-- texts of the window itself ({n}: view.fill)
M.UI = {
	window_title = { ja = "モビリティの時代", en = "Age of Mobility" },
	button_tooltip = { ja = "モビリティの時代：ルールと時代紹介", en = "Age of Mobility: rules and era introductions" },
	on = { ja = "オン", en = "On" },
	off = { ja = "オフ", en = "Off" },
	now = { ja = "今のゲームでの値（{1}年）", en = "In this game now ({1})" },
	now_no_year = { ja = "今のゲームでの値", en = "In this game now" },
	expected_now = { ja = "今年の期待速度（市外）: {1} km/h", en = "Expected speed this year (between towns): {1} km/h" },
	col_town = { ja = "町", en = "Town" },
	col_ratio_out = { ja = "市外の比", en = "Ratio between towns" },
	col_mult = { ja = "倍率", en = "Multiplier" },
	col_pollution = { ja = "公害の評価", en = "Pollution rating" },
	col_level = { ja = "レベル", en = "Level" },
	col_lowest = { ja = "いちばん低い評価", en = "Lowest rating" },
	col_demands = { ja = "需要の数", en = "Demands" },
	col_prosperity = { ja = "豊かさ（Lv12〜）", en = "Prosperity (Lv12+)" },
	prosperity_cell = { ja = "{1}/{2}種 +{3}%", en = "{1}/{2} types +{3}%" },
	more_towns = { ja = "ほか{1}町", en = "{1} more towns" },
	no_towns = { ja = "まだ値のある町はありません。", en = "No town has values yet." },
	expected_heading = { ja = "期待速度の推移（このゲームは{1}）", en = "Expected speeds (this game: {1})" },
	expected_none = { ja = "期待速度の表を読めませんでした。", en = "The expected speed table could not be read." },
	-- the grey line under the heading where the in-town column was
	-- (D-20261126-04: trips within a town are not rated)
	expected_town_off = { ja = "同じ町の中の移動には、速達性の上乗せは付きません。", en = "Trips within one town earn no trip speed bonus." },
	chart_intercity = { ja = "市外（ほかの町から）", en = "Between towns" },
	chart_plateau = { ja = "{1}は{2}年代から {3} km/h で一定。", en = "{1}: level at {3} km/h from the {2}s." },
	chart_this_game = { ja = "{1}（このゲーム、太線）", en = "{1} (this game, thick)" },
	chart_now = { ja = "今の年代", en = "This decade" },
	chart_plateau_mark = { ja = "頭打ち", en = "Levels off" },
	chart_scale_note = { ja = "縦軸は km/h。線が重なる所は同じ値です。", en = "Speeds in km/h. Where lines overlap, the values are the same." },
	table_show = { ja = "▼ 表で見る", en = "▼ Show as a table" },
	table_hide = { ja = "▲ 表を閉じる", en = "▲ Hide the table" },
	expected_note = { ja = "▶ が今の年代です。", en = "▶ marks the current decade." },
	cars_heading = { ja = "ゲーム中に各時代に登場する自家用車", en = "Cars in the game by decade" },
	cars_note = { ja = "各年代に登場する自家用車をすべて、登場年の順に並べています（ゲームのデータのまま、MOD の車も含み、どの文化圏も同じ）。期待速度は、車の普及の時期を参考に別に決めた表の値です。", en = "Every residents' car that appears in each decade, by the year it appears, as in the game's data (MOD cars included, the same in every cultural region). The expected speeds are a table of their own, drawn up with the cars' spread in mind." },
	cars_none = { ja = "ゲームの自家用車のデータをまだ読めていません。", en = "The game's car data has not been read yet." },
	col_car_name = { ja = "車", en = "Car" },
	col_car_top = { ja = "最高速度", en = "Top speed" },
	col_car_from = { ja = "登場年", en = "From" },
	col_year = { ja = "年代", en = "Decade" },
	col_expected_out = { ja = "市外の期待速度", en = "Expected between towns" },
	year_row = { ja = "{1}年代", en = "{1}s" },
	kmh = { ja = "{1} km/h", en = "{1} km/h" },
	region_heading = { ja = "文化圏", en = "Cultural region" },
	-- the era tab's values: name | value rows
	region_how = { ja = "決まり方", en = "Decided" },
	region_how_auto = { ja = "自動（マップの名前リストから）、{1}年に記録", en = "Automatically (from the map's name list), recorded in {1}" },
	region_how_set = { ja = "設定で選択、{1}年に記録", en = "Chosen in the settings, recorded in {1}" },
	region_moving_name = { ja = "移行中", en = "Moving" },
	region_moving = { ja = "{1}から{2}へ：期待速度はすでに{2}の値。公害の評価は{3}年から{4}年かけて移ります。", en = "From {1} to {2}: the expected speed already uses {2}'s values; the pollution rating moves over {4} years from {3}." },
	region_none = { ja = "文化圏はまだ決まっていません。", en = "The cultural region is not recorded yet." },
	decade_label = { ja = "{1}年代", en = "{1}s" },
	eras_heading = { ja = "時代紹介", en = "Era introductions" },
	eras_none = { ja = "まだ時代紹介はありません。", en = "No era introductions yet." },
	eras_hint = { ja = "年代のボタンを押すと、その年代の紹介が開きます。", en = "A decade's button opens its introduction." },
	popup_title = { ja = "時代紹介", en = "Era introduction" },
	-- the title bar of a one-off event's window (events.lua)
	event_title = { ja = "出来事", en = "Event" },
	-- not "{1}: {2}": some English titles have a colon of their own; the
	-- Japanese one with a full-width space between, as in the UI design
	-- (canvas 5)
	popup_heading = { ja = "{1}　{2}", en = "{1} — {2}" },
	vehicles = { ja = "新しく登場する車両", en = "New vehicles" },
	ended = { ja = "販売終了する車両", en = "Vehicles going off sale" },
	systems = { ja = "ゲームシステムの変化", en = "Changes to the game" },
	background = { ja = "時代背景", en = "Background" },
	sources = { ja = "出典", en = "Sources" },
	-- a vehicle list's count beside its title
	list_count = { ja = "{1} 件", en = "{1}" },
	-- beside the fold arrow (base's arrow has no words); not "閉じる":
	-- the popup's own button closes it
	show_more = { ja = "あと {1} 件", en = "{1} more" },
	show_less = { ja = "たたむ", en = "Show less" },
	-- the fold button's tooltip: base's "Show More" (ja.po「さらに表示」);
	-- base has no word for folding back
	show_more_tip = { ja = "さらに表示", en = "Show More" },
	show_less_tip = { ja = "たたむ", en = "Show less" },
	-- a vehicle row's icon tooltip (view.vehicleKind)
	kind_train = { ja = "鉄道", en = "Train" },
	kind_tram = { ja = "トラム", en = "Tram" },
	kind_bus = { ja = "バス", en = "Bus" },
	kind_truck = { ja = "トラック", en = "Truck" },
	kind_ship = { ja = "船", en = "Ship" },
	kind_airplane = { ja = "飛行機", en = "Aircraft" },
	kind_helicopter = { ja = "ヘリコプター", en = "Helicopter" },
	close = { ja = "閉じる", en = "Close" },
	page_next = { ja = "次へ", en = "Next" },
	page_prev = { ja = "戻る", en = "Back" },
	-- why Back / Next is greyed at an end (card_ui.why, D-20261117-45)
	page_first = { ja = "最初のページです", en = "This is the first page" },
	page_last = { ja = "最後のページです", en = "This is the last page" },
	page_count = { ja = "{1} / {2}", en = "{1} / {2}" },
	-- the cargo tables and chips (the levels of pollution control and the
	-- output boost, this game's perishable cargo)
	col_step_level = { ja = "レベル", en = "Level" },
	col_step_year = { ja = "年", en = "Year" },
	col_step_tech = { ja = "技術", en = "Technology" },
	col_step_cargo = { ja = "要る品目", en = "Cargo needed" },
	col_step_pollution = { ja = "公害・騒音", en = "Pollution, noise" },
	col_step_boost = { ja = "生産", en = "Production" },
	chip_no_town_tip = { ja = "町の需要にならないため、割増は付きません", en = "Towns never demand it, so it earns no surcharge" },
	-- a cargo chosen from candidates (each slot of pollution control, the
	-- boost's building material: D-20261117-56, D-20261120-26): the other
	-- candidates in their order, on the level that first asks it ({1} its
	-- first candidate, the chip; {2} the next, each further one after
	-- step_alt_then, an arrow: the order the choice goes by). aom-text's
	-- wording (2026-11-20): kept short; the arrow is in Lato and Noto Sans
	-- CJK, and whether the game draws it is for the e2e's screens
	step_alt = { ja = "（{1}を作る産業が無ければ {2}）", en = "(if nothing makes {1}: {2})" },
	step_alt_then = { ja = " → ", en = " → " },
	-- the levels tables by group (D-20261120-26): a small heading over each,
	-- the industries of a boost group after its name (read from the game;
	-- none when unreadable). Provisional words (aom-text)
	st_group_processing = { ja = "加工産業", en = "Processing industries" },
	st_group_raw = { ja = "原料産業", en = "Raw industries" },
	st_group_a = { ja = "炉を使う工場", en = "Furnace works" },
	st_group_b = { ja = "食品・繊維・紙の工場", en = "Food, textile and paper works" },
	st_group_c = { ja = "木工の工場", en = "Woodworking works" },
	st_group_d = { ja = "機械の工場", en = "Machinery works" },
	st_group_with = { ja = "{1}（{2}）", en = "{1} ({2})" },
	st_group_sep = { ja = "・", en = ", " },
	-- under the levels tables: how the cargo listed becomes an industry's
	-- (pollution control: the next candidate; the boost: left out, no
	-- substitute, D-20261120-26 item 3). Provisional words (aom-text)
	step_note_pollution = { ja = "候補のうち、その産業が自分で扱う品目と、増産の品目は飛ばして、次の候補を使います。その産業で実際に要る品目は、産業の窓のカードに出ます", en = "A candidate item the industry handles itself, or one of the boost's items, is passed over for the next candidate; the industry window's card shows what that industry actually needs" },
	step_note_boost = { ja = "その産業が自分で扱う品目は求めません。表で「（…を作る産業が無ければ …）」と候補が添えてある品目なら次の候補に替わり、ほかの品目は代わりなしで外れます。原料産業の増産は下の行のとおりです。その産業で実際に要る品目は、産業の窓のカードに出ます", en = "An item the industry handles itself is not asked for. One the table gives candidates for (\"if nothing makes …\") goes on to the next candidate; any other is left out, nothing in its place. Raw industries' boost is in the rows below. The industry window's card shows what that industry actually needs" },
	-- the economy tab's "now" block: vanilla's inflation setting as AoM
	-- reads it (price_index), then vehicle_aging's last month
	-- the economy tab's values (vehicle_aging's last month, the inflation
	-- setting): name | value rows
	value_inflation = { ja = "バニラの設定「インフレ」", en = "Vanilla's \"Inflation\" setting" },
	value_aged = { ja = "耐用年数を過ぎた車両", en = "Vehicles past their lifespan" },
	value_aged_cell = { ja = "{1}台（全{2}台）", en = "{1} of {2}" },
	value_aging_bill = { ja = "直近の月の経年分の請求（{1}年、物価指数をかける前）", en = "Last month's ageing bill ({1}, before the price index)" },
	aging_none = { ja = "まだありません（月の初めに数えます）", en = "None yet (counted at the start of each month)" },
	-- money as base writes it ($1,234,567)
	money = { ja = "${1}", en = "${1}" },
	-- the parts of a rule tab (view.lua ruleTab): their headings
	bg_heading = { ja = "背景", en = "Background" },
	hints_heading = { ja = "ヒント", en = "Hints" },
	features_heading = { ja = "この画面の機能", en = "Features on this tab" },
	-- the background's fold (tabs.BG_SHOWN): how many more paragraphs
	bg_more = { ja = "あと {1} 段落", en = "{1} more paragraphs" },
	rule_arrow = { ja = "→", en = "→" },
	-- what a value that cannot be read shows (J-12)
	dash = { ja = "—", en = "—" },
	-- the growth tab's ratings table (rules = "ratings")
	ratings_heading = { ja = "町の6つの評価（いちばん低い評価が成長を止める）", en = "The town's six ratings (the lowest holds growth back)" },
	col_rating = { ja = "評価", en = "Rating" },
	col_rating_lowers = { ja = "下げるもの（バニラ）", en = "Lowered by (vanilla)" },
	col_rating_mod = { ja = "この MOD では", en = "In this mod" },
	-- the era tab's table (rules = "regions")
	-- (not "the same end": the subsidy shares differ to the last)
	regions_heading = { ja = "文化圏で変わるもの", en = "What the cultural region changes" },
	col_region_what = { ja = "変わるもの", en = "What" },
	col_region_diff = { ja = "文化圏の違い", en = "Difference" },
	-- the economy tab's table (rules = "inflation"): vanilla's level names
	inflation_heading = { ja = "インフレの設定ごとの年の伸び", en = "Yearly growth by inflation setting" },
	col_inflation = { ja = "インフレ", en = "Inflation" },
	col_price_rate = { ja = "物価（年）", en = "Prices (a year)" },
	col_wage_rate = { ja = "賃金（年）", en = "Wages (a year)" },
	-- this year's values the features work with (J-12; view.lua values)
	value_price = { ja = "今年の物価指数", en = "Price index this year" },
	value_wage = { ja = "今年の人件費指数", en = "Wage index this year" },
	value_index = { ja = "×{1}", en = "x{1}" },
	-- (the era and region table's share of the modern level, before the
	-- difficulty value it multiplies)
	value_sensitivity = { ja = "今年の住民の公害の感度（現代の水準に対する割合）", en = "Residents' pollution sensitivity this year (share of the modern level)" },
	value_sensitivity_cell = { ja = "{1}・{2}年代: {3}", en = "{1}, {2}s: {3}" },
	value_sensitivity_cell_noregion = { ja = "{1}年代: {2}", en = "{1}s: {2}" },
	value_subsidy = { ja = "今年の補助の割合", en = "Subsidy share this year" },
	value_subsidy_cell = { ja = "{1}: {2}", en = "{1}: {2}" },
	value_express = { ja = "特急料金の基準", en = "Express fare thresholds" },
	value_express_cell = { ja = "特急 {1} km/h・急行 {2} km/h", en = "limited express {1} km/h, express {2} km/h" },
	value_express_year = { ja = "特急 {1} km/h・急行 {2} km/h（{3}年の判定）", en = "limited express {1} km/h, express {2} km/h (rated {3})" },
	-- while express_fare's floor holds (cars still slow)
	value_express_cell_floor = { ja = "特急 {1} km/h・急行 {2} km/h（下限）", en = "limited express {1} km/h, express {2} km/h (floor)" },
	value_express_year_floor = { ja = "特急 {1} km/h・急行 {2} km/h（{3}年の判定・下限）", en = "limited express {1} km/h, express {2} km/h (rated {3}, floor)" },
	-- from 1981 (express_fare's super tier open; never the floor then, at
	-- any factor): {1} super, {2} limited, {3} express, {4} the year rated
	value_express_cell_super = { ja = "超特急 {1} km/h・特急 {2} km/h・急行 {3} km/h", en = "super express {1} km/h, limited express {2} km/h, express {3} km/h" },
	value_express_year_super = { ja = "超特急 {1} km/h・特急 {2} km/h・急行 {3} km/h（{4}年の判定）", en = "super express {1} km/h, limited express {2} km/h, express {3} km/h (rated {4})" },
}

-- The rule tab that lists feature id and its rule rows about it (needs
-- names it), as { tab = key, rows = { row } }; nil when no tab lists it.
-- For the features' own tests, which check that their rules are told.
function M.rowsOf(id)
	for _, t in ipairs(M.TABS) do
		local listed = false
		for _, it in ipairs(t.features or {}) do if it.id == id then listed = true end end
		if listed then
			local rows = {}
			for _, g in ipairs(t.groups or {}) do
				for _, r in ipairs(g.rows) do
					for _, n in ipairs(r.needs or {}) do if n == id then rows[#rows + 1] = r break end end
				end
			end
			-- the tab where it has rows (cargo_freshness is listed in two)
			if #rows > 0 then return { tab = t.key, rows = rows } end
		end
	end
	return nil
end

-- F.strings key of a welcome page's heading (j nil) or paragraph j
function M.introKey(i, j)
	return "intro_p" .. i .. "_" .. (j and tostring(j) or "heading")
end

-- F.strings key of an approved background paragraph (backgrounds.lua)
-- ("S-B1" -> "bg_s_b1": string keys are lower case words)
function M.bgKey(id)
	return "bg_" .. (tostring(id):lower():gsub("[^%a%d]+", "_"))
end

-- the approved paragraph id, or nil when backgrounds is missing or lacks it
function M.bgText(id, backgrounds)
	local t = type(backgrounds) == "table" and type(backgrounds.TEXTS) == "table" and backgrounds.TEXTS[id] or nil
	if type(t) == "table" and type(t.ja) == "string" and type(t.en) == "string" then return { ja = t.ja, en = t.en } end
	return nil
end

-- every text as one flat { key = { ja, en } } table for F.strings. A rule
-- tab's own background paragraphs are tab_<key>_why<i> (i counting its own
-- only), its background headings tab_<key>_bgsub<i>, its rows
-- tab_<key>_r<n>_cond / _res (n counting through the groups), its group
-- titles tab_<key>_g<i>, its hints tab_<key>_hint<i>
function M.strings(backgrounds)
	if backgrounds == nil then backgrounds = M.BACKGROUNDS end
	local out = {}
	for k, t in pairs(M.UI) do out[k] = t end
	local function bg(id)
		local t = M.bgText(id, backgrounds)
		if t then out[M.bgKey(id)] = t end
	end
	out["tab_" .. M.INTRO.key] = M.INTRO.title
	for i, page in ipairs(M.INTRO.pages) do
		out[M.introKey(i)] = page.heading
		for j, p in ipairs(page.paras) do
			if p.check then
				-- (its texts: hints.lua, through aom_window's F.strings)
			elseif p.bg then bg(p.bg)
			elseif p.cond then
				out[M.introKey(i, j) .. "_cond"] = p.cond
				out[M.introKey(i, j) .. "_res"] = p.res
			else out[M.introKey(i, j)] = { ja = p.ja, en = p.en } end
		end
	end
	for _, tab in ipairs(M.TABS) do
		local k = "tab_" .. tab.key
		out[k] = tab.title
		out[k .. "_rules"] = tab.rulesTitle
		local own, subs = 0, 0
		for _, p in ipairs(tab.background or {}) do
			if p.bg then bg(p.bg)
			elseif p.sub then
				subs = subs + 1
				out[k .. "_bgsub" .. subs] = { ja = p.sub.ja, en = p.sub.en }
			else
				own = own + 1
				out[k .. "_why" .. own] = { ja = p.ja, en = p.en }
			end
		end
		local n = 0
		for gi, g in ipairs(tab.groups or {}) do
			if g.title then out[k .. "_g" .. gi] = g.title end
			for _, r in ipairs(g.rows) do
				n = n + 1
				out[k .. "_r" .. n .. "_cond"] = r.cond
				out[k .. "_r" .. n .. "_res"] = r.res
				if r.tip then out[k .. "_r" .. n .. "_tip"] = r.tip end
				if r.tmpl then out[k .. "_r" .. n .. "_tmpl"] = r.tmpl end
			end
		end
		for i, h in ipairs(tab.hints or {}) do out[k .. "_hint" .. i] = { ja = h.ja, en = h.en } end
	end
	for key, t in pairs(M.RATING_LOWERS) do out["rating_lowers_" .. key] = t end
	for key, t in pairs(M.RATING_MOD) do out["rating_mod_" .. key] = { ja = t.ja, en = t.en } end
	for i, r in ipairs(M.REGION_ROWS) do
		out["region_row" .. i .. "_what"] = r.what
		out["region_row" .. i .. "_diff"] = r.diff
	end
	return out
end

return M
