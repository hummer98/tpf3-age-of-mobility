<!-- Generated from the AoM window's background paragraphs by an external tool; do not edit by hand. -->

**English** | [日本語](#日本語)

# Design notes

Why Age of Mobility Rework's rules are as they are, area by area. The rules themselves (numbers, settings) are in [modio_description.md](modio_description.md) and in the game's AoM window; this page gives the reasons. The same paragraphs appear in the AoM window.

## The whole idea

Transport Fever 3 is an outstanding transport game, where every resident travels from home to a destination, vehicles really run, and towns grow as a result. But carrying passengers faster, or delivering cargo well before its deadline, brings the same fare and the same town experience. The more I played, the more it felt to me that the most efficient strategy was to "ignore industry, keep running old trains, and carry only passengers." I made this mod to make speed matter again.

## Expected speed

As the tea clippers racing to bring the new season's tea to London show, the history of transport has always been a battle for speed too. Yet vanilla offers little reward for carrying things fast; the penalty for being late is what stands out, and there is little to drive you towards efficient transport. So this mod brings in what passengers expect of their transport, the expected speed, and towns served faster than that earn more town experience. The expected speed rises with the times, and what residents demand keeps getting stricter.

Even so, within a town speed makes little difference. Stops are close together, so a faster vehicle saves hardly any time. That is why only trips between towns are compared with the expected speed, and that expectation keeps rising until motorways and high-speed railways become commonplace.

- Features: Town XP by trip speed

In vanilla, trams and light rail are very well favoured and railways tend to lose out. So the express fare applies to railways, and trams and light rail are left out. Speed is measured as the average running speed, with time at stops not counted: the map's scale puts stations much closer together than in history, so if stops were counted, a line's rating would depend more on how long boarding takes than on how fast its trains are. The express threshold levels off from the 1960s, when ordinary trains stop getting faster. The limited express threshold rises by decade so that the era's fast trains alone do not reach it, and the limited express's rate rises with it. The super express threshold, 150 km/h, is set as railways' last goal, reached only with a large investment in high-speed rail and a carefully planned layout of stations.

- Features: Express fares

## Pollution and industry

In vanilla, the more you ship from an industry, the more it grows by itself, and its pollution grows with it. The pollution an extension adds can be held down by each industry's own pollution control, so the automatic extension is the same as in vanilla. On top of that, you choose which industries to grow further through their upgrades (output boost and storage).

- Features: Industry auto-extension speed

Vanilla adds up the pollution of every industry in a town, yet leaves the player almost nothing to do about it other than not using them. So in this mod, an industry's pollution control is an upgrade that works only while you keep supplying it with cargo. Industries, like towns, need cargo delivered all the time, so keeping them running calls for a more developed distribution network.

- Features: Upgrades (pollution control, boost, storage), Pollution factors (no greenify effect)

> The industry upgrades were inspired by Stardorn's mod Industry Upgrades on mod.io. The idea of fitting an output boost and extra storage to each industry comes from it. Many thanks for a great idea.

A transport game should let you feel traction change. Run steam engines through a town and it gets dirty; electrify the line and it is clean. Yet in vanilla the drive made little difference to pollution, which never felt right. So this mod sets each vehicle's pollution and noise by its drive and year, keeps the stations' own pollution low, and is designed so that a vehicle's drive is what makes the pollution.

- Features: Vehicle pollution and noise, Modest station emissions

Vanilla's maintenance system is not a bad one in itself. But it meant building on the edge of town, away from the pollution and noise, and moving the buildings each time the town grew, an adjustment that never felt like fun. So in this mod, from 1970 a higher upkeep makes maintenance buildings and depots the clean type. The road and rail maintenance buildings make far less pollution and noise and stand in a small wood of their own, so they are easier to build right beside a town.

- Features: Clean maintenance buildings, Clean depots

Vanilla's greenify, which cuts an industry's pollution for good with a single permit, does not fit this mod's industry upgrades, which work only while they keep consuming cargo, so it is gone.

- Features: No industry greenify

## Town growth

Vanilla towns could mark you down for late cargo or for passengers kept waiting, but never rewarded you for carrying fast. This mod keeps those penalties as in vanilla, and makes towns grow faster the faster the public transport you give them.

- Features: Pollution sensitivity by era and cultural region

This mod sees a town's growth not as a matter of headcount but of how steadily the cargo it wants arrives. Even when the population does not grow, the town keeps growing as long as the cargo it wants keeps arriving.

- Features: Late-game town XP by prosperity

## Economy

In vanilla, "inflation" meant two effects. One: fare income falls a little with each rise of the company rank (by 25% at rank 15 by default). The other: buildings cost more to build and maintain in a jump every 20 years (levelling off at x6 in 2020), while track, roads, vehicles and fares stay at their 1900 amounts.

- Features: Price and wage indices, No rank fare correction

So in this mod inflation means what it says in everyday life: money losing its value. Fares, the costs of buildings, track and roads, and vehicle prices all rise together with the price index (1.5% a year at "Normal" inflation); each vehicle's crew cost follows the wage index (2.5% a year at "Normal").

In history, too, competition between transport companies pushed fares down while the cost of carrying kept rising, so lines paid less and less, and today's transport companies are pressed for the utmost efficiency. In this mod too, wages rise faster than prices as the eras pass, and lines that once paid their way with few passengers gradually stop paying.

- Features: Price and wage indices

If fares only grew with distance, transport within towns, where most rides are short, would be at far too great a disadvantage. So short rides pay one flat amount.

- Features: Minimum-distance fare

In vanilla, a vehicle past its lifespan suffers no penalty. This mod brings in ageing: a vehicle past its lifespan grows dearer to run and dirtier. And since in reality railway vehicles stay in service far longer than buses or trucks, rail is given longer lifespans.

- Features: Vehicle lifespans (rail lasts longer), Vehicle ageing

Vanilla ships each carried very little, and as the eras changed, much the same carry-anything ships simply came back, and ports handled cargo no faster after containers arrived than before. So in this mod cargo ships and tankers carry what the real ships of their era did: the bigger the ship, the less it costs per unit carried, but the longer it stays in port. From 1966 a container yard added to a port lightens that burden for the goods cargo (books, clothes, tools, food and the like) that large ships carry. Ships that take almost anything load and unload slowly, so ships built for one cargo, such as fishing boats, tankers and bulk carriers, keep a reason to be chosen.

- Features: Ship rework

## Era and cultural region

America, Europe and Japan differed in when cars spread and in how public transport grew. In this mod all three end up in the same place; the cultural regions differ in when they get there.

In vanilla a new era arrives with a single notification, and you hardly feel the times change. So each decade opens with the transport history of its time.

- Features: Era and cultural region

## Other features

These have no design note of their own here; see [modio_description.md](modio_description.md).

- Demands past level 11
- No rank fare correction
- Industry trade record
- Closing and attracting industries (raw industries from the perks' "Prospecting" tab, processing works from "Industry attraction")
- No vanilla prospecting
- No cleaning plant
- Industries placed with a reason
- Fresh cargo bonus
- Era music
- AoM window
- Strawberries

## 日本語

### 設計の考え方

Age of Mobility Rework のルールが、なぜそうなっているかを分野ごとにまとめたものです。ルールそのもの（数値や設定）は [modio_description.md](modio_description.md) とゲームの AoM ウィンドウにあり、ここでは理由を書きます。同じ段落は AoM ウィンドウにも出ます。

#### 全体の考え方

Transport Fever 3 は、住民一人ひとりが家から目的地まで移動し、車両が実際に走ることで町が育つ、運輸ゲームとしてとても高い水準の土台を持っています。ところが遊び込むほど、いちばん効率のよい戦略は「産業を使わず、古い列車を使い続けて、旅客だけを運ぶこと」になっていきました。この MOD は、「もっとこうだったら楽しいのではないか」を探るために作りました。運んだことに報い、上手に遊ぶほど報われるゲームを目指しています。

#### 期待速度と速達性

新茶をいち早くロンドンへ届けようと競ったティークリッパーの物語に代表されるように、運輸の歴史もまた、いつも“速さ”との戦いでした。ところがバニラには速く運ぶことへの報酬が乏しく、遅れたときのペナルティばかりが目立ち、効率のよい輸送を目指す動機づけに欠けていました。そこでこの MOD では、旅客が交通機関に寄せる期待（期待速度）という考え方を取り入れ、それを上回る速さで旅客が着いた町ほど、町の経験値が増えるようにしました。期待速度は時代とともに上がり、住民の求める水準はどんどん厳しくなっていきます。

とはいえ、町の中の移動は、速さで差がつきにくいものです。停留所の間が短いので、速い車両を入れても時間はほとんど縮まりません。そこで、期待速度と比べるのは町と町の間の移動だけにしました。その期待速度は、高速道路と高速鉄道が当たり前になる時代まで上がり続けます。

- 機能: 速達性で町の経験値を増やす

バニラでは、トラムとライトレールが非常に優遇されていて、鉄道が不利になりがちです。そこで特急料金は鉄道を対象にし、トラムとライトレールは外しました。速さは、停車時間を数えずに測ります。マップの縮尺のために駅の間は史実よりずっと短く、停車を含めて測ると、車両の速さより乗り降りにかかる時間で認定が決まってしまうからです。急行の基準は、ふつうの車両の速さが頭打ちになる1960年代から横ばいにしました。特急の基準は、その時代の速い車両を走らせるだけでは届かないよう年代ごとに上げ、そのぶん特急の率も時代とともに上げました。超特急の基準は 150 km/h です。高速鉄道に大きく投資し、駅の配置を綿密に計画してやっと届く、鉄道の最後の目標に位置づけました。

- 機能: 特急料金（速い路線の割増）

#### 公害と産業

バニラでは、運び出すほど産業が自動的に大きくなり、そのぶん公害も増えていきます。拡張で増える公害は、産業ごとの公害対策で抑えられるので、自動的な拡張はバニラと同じにしました。そのうえで、どの産業をさらに育てるかは、産業のアップグレード（増産と在庫の増強）でプレイヤーが選べます。

- 機能: 産業の自動拡張の速さ

バニラでは、町の中のすべての産業の公害を合算して評価するのに、プレイヤーには、その産業を「使わない」以外にほとんど打つ手がありませんでした。そこでこの MOD では、産業の公害対策を、貨物を供給し続けることで効くアップグレードとして作りました。町と同じく産業にも貨物を届け続ける必要があるので、産業を保つには、より高度な流通網を整えることになります。

- 機能: 産業のアップグレード（公害対策・増産・在庫）、公害の係数（緑化の効果を無効化）

> 産業のアップグレードは、Stardorn さんの MOD「Industry Upgrades」（mod.io）から着想を得ました。増産や在庫の増強を産業ごとに付けるという考え方は、この MOD がもとになっています。すばらしいアイデアをありがとうございます。

駆動方式の移り変わりが体感できてこそ、運輸のゲームです。町の中に蒸気機関車を走らせれば汚れ、電化すればきれいになります。ところがバニラでは、駆動方式による公害の差が小さく、納得感に欠けました。そこでこの MOD では、車両の公害と騒音を駆動方式と年式で決め直し、停留所や駅そのものの公害は控えめにして、車両の駆動方式が公害の元凶となるようデザインしました。

- 機能: 車両の公害と騒音、駅の公害・騒音を控えめに

バニラのメンテナンスの仕組み自体は悪くないと思います。ただ、公害や騒音を避けて町の外縁に建て、町が育つたびに移設する手間がかかり、その調整作業が面白いとは思えませんでした。そこでこの MOD では、1970年からは、高い維持費を払えばメンテナンス設備と車庫を低公害型にできるようにしました。道路と鉄道のメンテナンス設備は、公害と騒音を大きく抑えたうえで森で囲み、町のすぐそばにも設置しやすい施設にしました。

- 機能: 低公害型のメンテナンス設備、低公害型の車庫

許可1つで公害が永久に減るバニラの緑化は、貨物を使い続けている間だけ効くこの MOD の産業のアップグレードと相性が悪いため、なくしました。

- 機能: 産業の緑化を無効化

#### 町の成長

バニラの町は、貨物の遅延や旅客が待たされることで評価が下がることはあっても、速く運んだことで報われることはありませんでした。この MOD では、そのペナルティはバニラと同じく残したうえで、速い公共交通を提供するほど町が早く育つようにしました。

- 機能: 公害の感度を時代と文化圏で

町の成長は、人の数ではなく、欲しい貨物がどれだけ安定して届くかで決まるものと考えました。人口が伸びなくても、欲しい貨物が届き続ければ町は育ち続けます。

- 機能: 豊かさで終盤の町の経験値を増やす

#### 経済

バニラの「インフレ」は、2つの効果を指していました。1つは、会社のランクが上がるたびに運賃収入が少しずつ下がること（初期設定では、ランク15で25%減）。もう1つは、20年ごとに建物の建設費と維持費が一気に上がること（2020年に6倍で頭打ち）で、線路・道路・車両の費用と運賃は1900年のままです。

- 機能: 物価指数と人件費指数、ランクによる運賃補正をなくす

そこでこの MOD では、世間一般で言う「インフレ」と同じように、お金の値打ちが下がる仕組みにしました。運賃も、建物・線路・道路の費用も、車両の値段も、物価指数（インフレ「普通」で年1.5%）に合わせて同じ割合で上がります。車両ごとの乗務員の費用は、人件費指数（同じく年2.5%）に合わせて上がります。

また史実では、運輸会社どうしの競争で運賃が下がる一方、運送にかかるコストは上がり続けて採算は悪くなる一方となり、今日の運送会社は極限の効率を求められるようになりました。この MOD でも、時代が進むと人件費が物価より速く上がり、以前は少ない乗客でも採算が取れた路線が、次第に採算割れになっていきます。

- 機能: 物価指数と人件費指数

運賃が乗った距離に比例するだけだと、短い乗車の多い町の中の交通があまりに不利になります。そこで、短い乗車は一律の額にしました。

- 機能: 最低距離運賃（短い乗車は一律）

バニラでは、耐用年数を過ぎても車両にペナルティはありません。この MOD では、耐用年数を過ぎた車両の費用と公害が増えていく経年劣化を入れました。そのうえで、鉄道の車両は現実にはバスやトラックよりずっと長く使われるので、耐用年数を長く取りました。

- 機能: 車両の耐用年数（鉄道は長持ち）、車両の経年劣化

バニラの船は、1隻で運べる量がとても小さく、時代が変わっても、何でも運べる似た船が出てくるだけで、コンテナが登場した後も、港の荷役の速さは変わりませんでした。そこでこの MOD では、貨物船とタンカーの積載量をその時代の実際の船に合わせて直し、大きい船ほど運ぶ量あたり安く、そのかわり港で長く止まるようにしました。1966年からは、港に建てるコンテナヤードで、大型船が運ぶ商品貨物（本・衣類・工具・食料など）ではその足かせが軽くなります。何でも積める船は港での積み下ろしを遅くし、漁船・タンカー・ばら積み船のように積むものの決まった船に、選ぶ理由が残るようにしました。

- 機能: 船の見直し

#### 時代と文化圏

アメリカ・ヨーロッパ・日本では、自家用車が広まった時期も、公共交通の育ち方も違いました。この MOD では、行き着く先は同じで、そこへ至る時期が文化圏ごとに違うことで、その違いを表します。

バニラでは、新しい時代の訪れは通知1つだけで、時代が変わったことを感じにくいものでした。そこで10年ごとに、その時代の交通の出来事を紹介します。

- 機能: 時代と文化圏

#### そのほかの機能

ここに設計の説明が無い機能です。中身は [modio_description.md](modio_description.md) を見てください。

- Lv12 以降も需要を増やす
- ランクによる運賃補正をなくす
- 産業の取引実績
- 産業の閉鎖と誘致（原料の産業はパークの「資源調査」、加工の産業は「産業の誘致」のタブ）
- バニラの資源調査を無効化
- 清掃工場を無効化
- 産業の出る場所に理由を持たせる
- 生鮮貨物の鮮度のご褒美
- 時代の BGM
- AoM ウィンドウ
- いちご
