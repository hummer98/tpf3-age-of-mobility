# mod.io page text

Name and description for the mod.io page, English first, then Japanese.
The in-game mod list text (_metadata/modinfo.json, and mod_name / mod_desc
in strings.json) is generated from tools/generate.lua (M.META); this page is
the same text formatted for the web, with the motivation and the picture
licences added and a start of its own.
The page opens with the news of the latest version, one line in each
language, replaced at every release. Each language then starts with the
introduction, an example, four points and the link to the Player's Guide.
The first and the last of M.META's notes (a new game, the languages) are
among the points, not in the page's notes; the languages point has the
page's own words. The last point is the introduction's last sentence.
Tests keep the introduction, what changes, the feature lines, the
recommended mods and the other notes the same word for word, with a table
row in both sections for every feature but the hidden ones and the
development settings.
Feature names are the ones the settings screen shows (strings.json).

**v0.12.0 (2026-12-27)**: The clean road and rail maintenance buildings, available from 1970, now stand in a small wood of their own and make 80% less pollution and noise than the standard type. The AoM window now also shows how long passengers from other towns take to reach each town, from walking and waiting to riding and changing.

**v0.12.0（2026-12-27）**: 1970年から建てられる道路と鉄道の低公害型のメンテナンス設備が、森に囲まれた施設に変わりました。公害と騒音は、標準型より80%少なくなっています。AoM ウィンドウでは、ほかの町から来た旅客が、歩く・待つ・乗る・乗り換えにどれだけ時間をかけたかを、町ごとに見られます。

## en

**Age of Mobility Rework**

A large rework that makes speed matter again in Transport Fever 3. It redoes the rules for transport, towns and pollution from 1900 to the 2030s.

For example, a railway line averaging 88 km/h between stops in the 1950s is rated a "limited express", and its passengers pay 40% more. In the 1980s, the same speed only makes it an "express", and the surcharge is 15%.

- Start a **new game** with this mod. Adding it to a game in progress is not recommended.
- It is made for players who already know the vanilla game, and is best played on **Hard**.
- All texts are available in the game's 13 languages. The author writes in Japanese; the rest are AI translations.
- The numbers are tuned through test play and may change between versions.

New to AoM? The [Player's Guide](https://mod.io/g/transportfever3/r/aom-players-guide-how-to-keep-your-company-going-from-1900-to-2030) covers what happens when, from 1900 to 2030, and what to do about it.

### Motivation

Getting there fast has long mattered in the history of transport, as when the tea clippers raced to be first to London with the new season's tea. I think it matters just as much in a transport game.

Transport Fever 3 is an outstanding transport game, where towns grow out of the trips of every single resident and the movement of vehicles. Being fast, though, brings little reward. Carrying passengers faster, or delivering cargo well before its deadline, brings the same fare and the same town experience. A faster new model raises costs by as much as it raises earnings, and pollutes more as well. The more cargo you haul, the dirtier the town gets. Residents mind pollution just as much in 1900 as in 2000. The more I played, the more it felt to me that the most efficient strategy was to ignore industry, keep running old trains and carry only passengers.

This mod therefore reworks the rules for transport, towns, pollution and the economy around three themes.

- **Fast trips.** The more you beat the speed people of the era expect when bringing passengers in from other towns, the more the town they arrive in grows. Fast railway lines earn express fares, and fresh cargo brings higher fares and more town experience the sooner it arrives.
- **Dealing with pollution.** You can cut a town's pollution with the pollution control you fit to each industry and with the vehicles and buildings you choose.
- **Strategy that changes with the era.** The speed people expect, how much they mind pollution, and wages all rise with the times. What worked in 1900 works less and less well later on.

Beyond these three, hauling cargo to develop your industries now also leads to town growth and higher income.

### What changes

- **Trip speed and express fares.** The travel speed of residents arriving by public transport from another town is compared with the expected speed of the era. The more they beat it, the more experience their destination town gains. Fast railway lines are rated "express" or "limited express" and earn a surcharge on their fares. Fresh cargo such as meat and fish also earns higher fares and more town experience the sooner it is delivered.
- **Pollution control for industries.** Pollution control can be fitted to each industry. It works only while you keep delivering the cargo it needs. In 1900 residents' pollution sensitivity is a quarter of the modern level, and it rises with the era. Vanilla's "industry greenify" and cleaning plant are no longer available.
- **Vehicle pollution and ageing.** A vehicle's pollution and noise depend on its type of drive and the year it was introduced. Among land vehicles, steam pollutes the most, and electric vehicles hardly at all. Once a vehicle is past its lifespan, its running cost keeps rising every year.
- **Cultural regions and era introductions.** Each map belongs to one of three cultural regions: Europe, North America or Japan. The region decides when the expected speed and the pollution sensitivity rise. Every ten years a pop-up introduces an event from that region's history of transport and pollution. In every region, the music changes to styles popular in that era.
- **Prices and wages.** Fares and costs both rise with prices, and wages rise faster than prices. Every vehicle also pays a fixed crew cost each month. As in history, wages become a heavier burden as the years go by, and small, little-used lines become harder to keep running.
- **Boosting and attracting industries.** Deliver cargo to a processing industry, or workers and food to a raw industry such as a mine or a farm, to boost its output. You can also close industries you don't need and attract new ones to the edge of a town.
- **Ships and container yards.** Cargo ships and tankers have the capacity of real ships of their era. The bigger the ship, the less it costs to run per unit carried, and the longer it takes to load and unload in port. From 1966, large ships load and unload goods cargo such as books and tools faster at a container yard built in a port.
- **Unlocking new industries.** As more towns reach higher levels, new cargo is unlocked one type at a time, and its industries appear on the map. Towns' demands keep growing past level 11.
- The rules and this game's current values are in the window behind the AoM button at the top left.

### Features

Each can be switched on or off in the mod settings; on by default, except the development settings in the Notes.

| Feature | What it does |
|---|---|
| Industry auto-extension speed | Choose how fast industries extend on their own: same as vanilla, slow, very slow or stop. |
| No industry greenify | Removes the company rank reward that cuts an industry's pollution by 90% for good with a single permit. |
| No rank fare correction | Fares no longer fall as your company rank rises. |
| Demands past level 11 | Past level 11, towns ask for one more type of cargo every 2 levels. |
| Industries unlocked by the town pyramid | The "town pyramid" ranks towns by level. As it rises, new cargo is unlocked one type at a time, starting with the least processed, and its industries appear on the map. Demands from level 5 up take unlocked cargo only. |
| Era and cultural region | Sets the cultural region to Europe, North America or Japan, and introduces the era every ten years. |
| Pollution sensitivity by era and cultural region | Residents' pollution sensitivity rises with the era from a low level in 1900. It reaches vanilla's level in the 2010s in Europe and in the 2000s in North America and Japan. |
| Town XP by trip speed | The more public transport from other towns beats the era's expected speed, the more town experience a town gains, up to 1.5 times. |
| AoM window | The AoM button at the top left opens a window with the rules, the era introductions so far, statistics of the last 12 months, passengers' travel times by town and the company's records. A newspaper's extra edition opens at the company's milestones, such as its first express or its first train to reach 100 km/h. |
| Minimum-distance fare | Rides up to the minimum distance pay a flat fare; longer rides pay by distance as in vanilla. |
| Cargo base charge | Adds a base charge per item to cargo fares. Each item earns more, so short hauls pay off more easily. |
| Price and wage indices | Prices and wages rise over the years and affect fares, freight income, construction costs, upkeep, vehicle prices and running costs. Every vehicle also pays a fixed crew cost each month. The bank's loan offers rise with prices too, and further for a company with a large income. The gameplay setting "Inflation" sets how fast prices and wages rise. |
| Pollution factors (no greenify effect) | Industries' pollution and noise are lowered by the pollution control fitted to each industry, not by greenify. |
| Clean maintenance buildings | From 1970, road, rail and water maintenance buildings also come in a clean version with less pollution and noise and higher upkeep. The clean road and rail buildings stand in the middle of a 75 m by 75 m site, surrounded by trees. |
| Clean depots | From 1970, bus, truck, tram, rail and water depots also come in a clean version with less pollution and noise and higher upkeep. |
| Industry trade record | Records each industry's shipping rating every month. It only keeps the record and changes nothing in the game. |
| Closing and attracting industries | Close an industry from its window, or attract one from "Perks" in the build menu by choosing a town. Both cost money. An attracted industry is built at the edge of the town in about 30 to 45 days. You can attract the next one after 5 years, or sooner by shipping enough from the last one. |
| Upgrades (pollution control, boost, storage) | Fit pollution control, an output boost or bigger storage from the industry window. Each has a fitting cost and a monthly upkeep. Pollution control and the boost work only while you keep delivering the cargo they need. A raw industry's boost needs food and workers brought by your lines. Higher levels of pollution control and the boost become available as the years go by. |
| Vehicle pollution and noise | Vehicles' pollution and noise follow their type of drive and the year they were introduced. Among land vehicles, steam is the dirtiest and electric the cleanest. Among vehicles with the same drive, newer ones are cleaner and quieter per passenger. Electric trams and combustion buses also differ in noise by model, and PCC-type trams are quiet. Older bulk wagons and dump trucks give off dust even when standing still. |
| Express fares | Railway lines whose average running speed reaches the era's thresholds are rated "express" or "limited express", and all their passengers pay a surcharge. From 1981, lines at 150 km/h or more are rated "super express" and earn double fares. |
| Vehicle ageing | Past their lifespan, vehicles' running costs keep rising every year, and their pollution and noise rise to a fixed limit. Replacing the vehicle resets this. |
| Vehicle lifespans (rail lasts longer) | Sets lifespans close to real ones for each kind of vehicle: 15 years for buses and trucks, 35 for rail, 30 for ships and 25 for aircraft. |
| Late-game town XP by prosperity | In towns of level 12 and up, passengers arriving by public transport bring more town experience the more of the requested cargo types arrive steadily, up to 1.5 times. |
| Modest station emissions | Cuts the pollution of stations, stops and terminals to about a quarter and their noise to about half. |
| Fresh cargo bonus | The sooner fresh cargo such as meat, beverages, fish and vegetables reaches a town, the more it earns in fares and town experience, up to 1.3 times. |
| Strawberries | Adds strawberries, a new fresh cargo that spoils quickly, and the strawberry farm that grows them. In 1910 the largest town starts to ask for strawberries, and one farm opens some distance away. Each item brings 8 times the town experience of vegetables. |
| Era music | Plays music in the styles popular at the time, three tracks for each decade. A playlist you picked by hand in the jukebox keeps playing. |
| No vanilla prospecting | Removes vanilla's prospecting, which may or may not find a resource. Raw industries can be attracted with "Closing and attracting industries" instead. |
| Industries placed with a reason | Processing plants that need many workers tend to appear near towns, and raw industries such as farms and mines near others of their kind. |
| No cleaning plant | Removes vanilla's cleaning plant from the build menu. The plant clears all pollution in range, whatever the source. Cleaning plants already built keep working. |
| Ship rework | Reworks the capacity of cargo ships and tankers and the running costs of all ships. The bigger the ship, the less it costs per unit carried. From 1966 you can build container yards in ports. Three cargo ships become container ships that carry goods cargo only, and two small passenger ships are added. |

### Recommended with

- Public Roads (mod.io 6460963): Car-only roads are free, while bus and tram roads and tracks cost money. Public roads belong to everyone and transit infrastructure to the operator, which fits this mod.
- Speed Limit Tool (mod.io 6432974): Sets speed limits per road or track section.
- Industry Pollution Display (mod.io 6536959): Shows pollution and noise as numbers in the windows of industries, depots and maintenance buildings, so you can see how much pollution control and clean buildings have cut them.

### Notes

- It is not meant to be used together with other mods that greatly change the economy or industries.
- A save that has passed 1910 with **Strawberries** switched on is not expected to load once the mod is removed. Switching the feature off later leaves the strawberries and the farm in place.
- **Before removing the mod** from any other save, demolish the clean road and rail maintenance buildings and save. Then load that save with the mod's features switched off in the mod settings, play on a little, save again and remove the mod. The pollution, noise and upkeep of clean ship maintenance buildings and clean depots may go back to the standard values.
- When reporting a problem, include the lines starting with `[AgeOfMobility]` from the game log, stdout.txt.
- The settings "Development test tools" and "Processing time meter" are for development. Leave them off for normal play.

License: MIT © 2026 hummer

The pictures of the era introductions and the events are not under MIT: each keeps its own licence (public domain, CC0, CC BY or CC BY-SA, cut and resized; changed copies of CC BY-SA photos under the same licence), and the photographer and licence show under the picture in the game. AI-generated pictures say so there. Licences: CC0 <https://creativecommons.org/publicdomain/zero/1.0/>, CC BY 2.0 <https://creativecommons.org/licenses/by/2.0/>, CC BY 4.0 <https://creativecommons.org/licenses/by/4.0/>, CC BY-SA 2.0 <https://creativecommons.org/licenses/by-sa/2.0/>, CC BY-SA 3.0 <https://creativecommons.org/licenses/by-sa/3.0/>, CC BY-SA 4.0 <https://creativecommons.org/licenses/by-sa/4.0/>.

## ja

**Age of Mobility Rework（モビリティの時代）**

Transport Fever 3 に、「早く運ぶこと」の意味を取り戻す大型改修 MOD です。1900年から2030年代までの、交通・町・公害のルールを作り直しています。

たとえば1950年代に、駅の間を平均時速88kmで走る鉄道の路線は「特急」に認定され、旅客の運賃が40%上がります。1980年代には、同じ速さでは「急行」にしかならず、割増は15%です。

- **新しいゲーム**で始めてください。途中での導入はおすすめしません。
- バニラに慣れた人に向けた MOD です。難易度は**ハード**をおすすめします。
- ゲームの 13 言語すべてで読めます。日本語以外は、作者の日本語から AI で訳しています。
- 数値はテストプレイで調整を続けており、版によって変わることがあります。

この MOD をはじめて遊ぶ方へ: 1900年から2030年まで、いつ何が起きて、何をすればよいかは、[プレイガイド](https://mod.io/g/transportfever3/r/aom-players-guide-ja)にあります。

### Motivation

新茶をいち早くロンドンへ届けようと競ったティークリッパーのように、運輸の歴史では、早く運ぶことが大事にされてきました。運輸ゲームにとっても大事な視点だと、私は思っています。

Transport Fever 3 は、住民一人ひとりの移動と車両の動きから町が育っていく、とても水準の高い運輸ゲームです。ただ、早く運んでも見返りはほとんどありません。旅客を速く運んでも、貨物を期限よりずっと早く届けても、1回の運賃や町の経験値は同じです。速い新型の車両に替えると、稼ぎが増えた分だけ費用が増え、公害も増えます。貨物を運ぶほど町は汚れます。住民が公害を気にする度合いは、1900年でも2000年でも変わりません。遊び込むうちに、いちばん効率のよい戦略は「産業を使わず、古い列車を使い続けて、旅客だけを運ぶこと」だと感じるようになりました。

そこでこの MOD では、次の 3 つを柱に、交通・町・公害・経済のルールを作り直しました。

- **速達性。** ほかの町から来る旅客を、その時代の人々が期待するより速く運ぶほど、着いた町がよく育ちます。速い鉄道の路線には特急料金が付き、生鮮貨物も早く届けるほど運賃と町の経験値が増えます。
- **公害への対策。** 産業ごとに付ける公害対策と、車両や設備の選び方で、町の公害を減らせます。
- **時代で変わる戦略。** 人々が期待する速さも、公害を気にする度合いも、人件費も、時代とともに上がります。1900年にうまくいったやり方は、後の時代には通用しにくくなります。

このほか、貨物を運んで産業を育てることも、町の成長や収入につながるようにしました。

### 何が変わるか

- **速達性と特急料金。** ほかの町から公共交通で来た住民の移動の速さを、時代ごとの期待速度と比べます。期待速度より速いほど、着いた町の経験値が増えます。速い鉄道の路線は「急行」「特急」に認定され、運賃に割増が付きます。肉や魚などの生鮮貨物も、早く届けるほど運賃と町の経験値が増えます。
- **産業の公害対策。** 産業ごとに公害対策を付けられます。対策は、決まった貨物を届け続けている間だけ効きます。住民の公害の感度は、1900年には現代の4分の1で、時代とともに上がります。バニラの「産業の緑化」と清掃工場は使えなくなります。
- **車両の公害と経年劣化。** 車両の公害と騒音は、駆動方式と年式で決まります。陸の車両では、公害は蒸気がいちばん多く、電気ではほとんど出ません。耐用年数を過ぎた車両は、運行費が年ごとに増え続けます。
- **文化圏と時代紹介。** マップは欧州・北米・日本のどれかの文化圏になり、期待速度や公害の感度が上がる時期が変わります。10年ごとに、その文化圏の交通と公害の出来事をポップアップで紹介します。BGM は、どの文化圏でも、その時代に流行った様式の曲に切り替わります。
- **物価と人件費。** 運賃も費用も物価に合わせて上がり、人件費は物価より速く上がります。車両1台ごとに、乗務員の固定費が毎月かかります。史実と同じように、時代が進むほど人件費の負担が重くなり、利用の少ない小さな路線は維持が難しくなっていきます。
- **産業の増産と誘致。** 加工の産業は貨物を、鉱山や農場などの原料の産業は労働者と食料を届けると、増産できます。要らない産業を閉鎖したり、新しい産業を町の外れに誘致したりもできます。
- **船とコンテナヤード。** 貨物船とタンカーの積載量を、その時代の実際の船に合わせました。大きい船ほど、運ぶ量あたりの運行費は安く、港での積み下ろしには時間がかかります。1966年からは、港にコンテナヤードを建てると、本や工具などの商品貨物を大型船に速く積み下ろしできます。
- **新しい産業の解禁。** レベルの高い町が増えると、新しい貨物が1つずつ解禁され、その産業が地図に現れます。町の需要は、Lv12 以降も増え続けます。
- ルールの説明と今のゲームでの値は、左上の AoM ボタンのウィンドウで見られます。

### 機能

設定で1つずつオン／オフできます。開発用のものを除き、初期値はオンです。

| 機能 | 内容 |
|---|---|
| 産業の自動拡張の速さ | 産業が自動で拡張する速さを、バニラと同じ・ゆっくり・とてもゆっくり・止める から選べます。 |
| 産業の緑化を無効化 | 許可1つで産業の公害をずっと9割減らせる、会社ランクの報酬を外します。 |
| ランクによる運賃補正をなくす | 会社ランクが上がっても、運賃が下がらなくなります。 |
| Lv12 以降も需要を増やす | Lv12 以降も、町の欲しがる貨物が2レベルごとに1種ずつ増えます。 |
| 町のピラミッドで産業を解禁 | 町をレベルの高い順に並べた「町のピラミッド」が高くなると、加工の回数の少ない貨物から1つずつ解禁され、その産業が地図に現れます。Lv5 から上の需要には、解禁された貨物だけが入ります。 |
| 時代と文化圏 | 欧州・北米・日本から文化圏を決め、10年ごとに時代を紹介します。 |
| 公害の感度を時代と文化圏で | 住民の公害の感度が、1900年の低い水準から時代とともに上がります。欧州は2010年代、北米・日本は2000年代に、バニラと同じ水準に届きます。 |
| 速達性で町の経験値を増やす | ほかの町からの公共交通での速さが時代の期待を上回る町ほど、町の経験値が増えます。最大で1.5倍です。 |
| AoM ウィンドウ | 左上の AoM ボタンで、ルールの説明、これまでの時代紹介、直近12か月の統計、町ごとの旅客の移動時間、会社の最高記録を見られるウィンドウを開きます。会社の路線が初めて急行に認定されたときや、列車が初めて時速100kmに達したときなどには、新聞の号外が開きます。 |
| 最低距離運賃（短い乗車は一律） | 最低距離までの短い乗車は一律の運賃、それより長い乗車はバニラと同じ距離比例の運賃です。 |
| 貨物の基本料金 | 貨物の運賃に、1個ごとの基本料金を追加します。1個あたりの収入が増えるので、短い距離の輸送でも割に合いやすくなります。 |
| 物価指数と人件費指数 | 物価と人件費が年とともに上がり、運賃と貨物の収入、建設費、維持費、車両の価格と運行費に効きます。車両1台ごとに、乗務員の固定費も毎月かかります。銀行の融資の額も物価とともに上がり、収入の多い会社ではさらに増えます。上がる速さは、ゲームプレイ設定の「インフレ」で選べます。 |
| 公害の係数（緑化の効果を無効化） | 産業の公害と騒音が、緑化ではなく、産業ごとに付けた公害対策で下がるようになります。 |
| 低公害型のメンテナンス設備 | 1970年から、道路・鉄道・船のメンテナンス設備に、公害と騒音が少なく維持費が高い低公害型が加わります。道路と鉄道の低公害型は、75m四方の敷地の中央に建物があり、周りを森が囲みます。 |
| 低公害型の車庫 | 1970年から、バス・トラック・トラム・鉄道・船の車庫に、公害と騒音が少なく維持費が高い低公害型が加わります。 |
| 産業の取引実績 | 産業ごとの出荷の評価を、毎月記録します。記録するだけで、ゲームの動きは変えません。 |
| 産業の閉鎖と誘致 | 産業ウィンドウから産業を閉鎖でき、建設メニューのパークから、町を選んで産業を誘致できます。どちらも費用がかかります。誘致した産業は、30〜45 日ほどで町の外れに建ちます。次の誘致は、5年待つか、誘致した産業から十分な量を運び出すとできるようになります。 |
| 産業のアップグレード（公害対策・増産・在庫） | 産業ウィンドウから、公害対策・増産・在庫の増強を付けられます。どれも、設置費と毎月の維持費がかかります。公害対策と増産は、決まった貨物を届け続けている間だけ効きます。原料の産業の増産には、路線で運んだ労働者と食料が要ります。公害対策と増産は、時代が進むほど上のレベルを付けられます。 |
| 車両の公害と騒音 | 車両の公害と騒音を、駆動方式と年式で決め直します。陸の車両では、蒸気がいちばん汚く、電気がいちばんきれいです。同じ方式なら、新しい車両ほど、運ぶ人数あたりではきれいで静かです。電気のトラムと内燃機関のバスは型ごとにも騒音が違い、PCC 型のトラムは静かです。古い年代のばら積みの貨車とダンプは、止まっていても粉じんを出します。 |
| 特急料金（速い路線の割増） | 走行時の平均速度が時代ごとの基準に届いた鉄道の路線は、「急行」「特急」に認定され、乗客全員の運賃に割増が付きます。1981年からは、150 km/h 以上の路線が「超特急」になり、運賃が2倍になります。 |
| 車両の経年劣化 | 耐用年数を過ぎた車両は、運行費が年ごとに増え続け、公害と騒音も一定のところまで増えます。買い替えれば元に戻ります。 |
| 車両の耐用年数（鉄道は長持ち） | 車両の耐用年数を、種類ごとの現実の目安に合わせます。バス・トラックは15年、鉄道は35年、船は30年、飛行機は25年です。 |
| 豊かさで終盤の町の経験値を増やす | Lv12 以上の町で、町が求める貨物のうち、安定して届く種類が多いほど、公共交通で旅客が着いたときの町の経験値が増えます。最大で1.5倍です。 |
| 駅の公害・騒音を控えめに | 駅・停留所・ターミナルが出す公害を約4分の1、騒音を約半分にします。 |
| 生鮮貨物の鮮度のご褒美 | 肉・飲料・魚・野菜などの生鮮貨物を町に早く届けるほど、運賃と町の経験値が増えます。最大で1.3倍です。 |
| いちご | 傷みやすい新しい生鮮貨物「いちご」と、産地の「いちご農園」を追加します。1910年に一番大きい町がいちごを求めるようになり、離れた場所に農園が1つ拓かれます。1個あたりの町の経験値は、野菜の8倍です。 |
| 時代の BGM | その時代に流行った様式の BGM を、年代ごとに3曲流します。ジュークボックスで手で選んだプレイリストは残します。 |
| バニラの資源調査を無効化 | 見つかるかどうかが運次第の、バニラの資源調査を外します。原料の産業は「産業の閉鎖と誘致」で誘致できます。 |
| 産業の出る場所に理由を持たせる | 人手の要る加工の工場は町の近くに、農場や鉱山などの原料の産業は同じ種類の産業の近くに出やすくなります。 |
| 清掃工場を無効化 | 範囲内の公害を出どころによらず消すバニラの清掃工場を、建設メニューから外します。すでに建てたものは、そのまま動きます。 |
| 船の見直し | 貨物船とタンカーの積載量と、すべての船の運行費を決め直します。大きい船ほど運ぶ量あたり安くなります。1966年から、港にコンテナヤードを建てられます。貨物船のうち3種類は、商品貨物だけを運ぶコンテナ船になります。旅客の小型船を2種類追加します。 |

### 併用をおすすめする MOD

- Public Roads（mod.io 6460963）：車だけの道路は無料、バス・トラムの道路と線路は有料になります。一般道は公共のもの、公共交通の設備は事業者の負担、という考え方がこの MOD と合います。
- Speed Limit Tool（mod.io 6432974）：道路や線路の区間ごとに制限速度を変えられます。
- Industry Pollution Display（mod.io 6536959）：産業・車庫・メンテナンス設備のウィンドウに、公害と騒音を数字で出します。公害対策や低公害型の設備で、どれだけ減ったかが分かります。

### 注意

- 経済や産業を大きく変えるほかの MOD との併用は、想定していません。
- 「**いちご**」がオンのまま1910年を過ぎたセーブは、MOD を外すと読み込めなくなる見込みです。後から機能をオフにしても、いちごと農園は残ります。
- それ以外のセーブで **MOD を外すとき**は、先に道路と鉄道の低公害型のメンテナンス設備を撤去してセーブしてください。次に、MOD の設定で機能をオフにしてそのセーブを読み込み、少し進めてセーブしてから外します。船のメンテナンス設備と車庫の低公害型は、公害・騒音・維持費が標準型の値に戻ることがあります。
- 不具合の報告には、ゲームのログ stdout.txt の `[AgeOfMobility]` で始まる行を添えてください。
- 設定の「開発用の試験の機能」「処理時間の計測」は開発用です。ふだんのプレイではオフのままにしてください。

ライセンス：MIT © 2026 hummer

時代紹介とイベントの絵は MIT ではなく、それぞれの許諾（パブリックドメイン・CC0・CC BY・CC BY-SA。切り抜きと縮小をしており、CC BY-SA の写真の改変版は同じ許諾）に従います。撮影者と許諾は、ゲームの中の絵の下に出します。AI 生成の絵は、そこにそう書きます。許諾の本文: CC0 <https://creativecommons.org/publicdomain/zero/1.0/>、CC BY 2.0 <https://creativecommons.org/licenses/by/2.0/>、CC BY 4.0 <https://creativecommons.org/licenses/by/4.0/>、CC BY-SA 2.0 <https://creativecommons.org/licenses/by-sa/2.0/>、CC BY-SA 3.0 <https://creativecommons.org/licenses/by-sa/3.0/>、CC BY-SA 4.0 <https://creativecommons.org/licenses/by-sa/4.0/>。
