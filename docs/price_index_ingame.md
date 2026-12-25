# price_index（物価指数）車両価格の書き換え・建設の差額・毎月の請求: ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'price_index' stdout.txt` でこの機能の行が出る。

車両の購入価格は、読み込み直後と年替わりに「名目 × 物価指数」で資源に書く（`content/features/price_index/catalogue_price.lua`、price_probe で効くことを確かめ済み 2026-11-16）。
線路・道路・橋・トンネル・踏切は実行中に `cost` を書けない（`cannot write to read only member 'cost'`、2026-11-16）ので書かない。代わりに建設の直後（onPostBuildProposal の `param[2].costs`）に「費用 ×（P − 1）」を 建設 / 道路・線路 の行に記帳する。

## 0. 準備
- 1950年以降のセーブ（指数が 1 でない年）を使う。1900年の新規ゲームでは何も書かない（`catalogue prices 1900: price index 1.000, prices nominal`）。
- 比べる元の値（名目）は、price_index をオフにしてロードしたときの値。設定はロードごとにしか変わらないので、オフでロード → 値を控える → オンにしてロード、の順にする。

## 1. 書いたか（読み込み直後）
- ロードのあと、時間を進めて数秒以内に1行出る:
  `price_index: catalogue prices <年> (after load): price index <P> (1.5% a year) | vehicle models N: … written, … left, e.g. <名前> price <名目> -> <今の値>`（線路・道路・橋・トンネル・踏切は出ない）
- 年が変わると `(from <前の指数>)` の行が1回だけ出る。年の途中でまた出たら不具合。
- 書けなかった資源は、同じ読み込みの同じ年にはやり直さない（次の年か次の読み込みで）。`… of … not written` は種類ごとに年1回までしか出ない。
- `… : not listed (…)`、`catalogue prices: <種類> failed: …`、`… of … not written` が出たら、行をそのまま報告する。
- `the load marker has no stamp` が出たら、何も書いていない（ロード時の行 `load-time:` を見る。SKIPPED ならゲームを再起動する）。

## 2. 線路・道路の建設（建設の直後の差額）
1. 指数 P をログの行から控える（例: 1950年は 2.105）。
2. 直線の線路（標準）を 1 区間引く。プレビューの費用 C（バニラの額）と、引いた前後の所持金の差を控える。
3. 期待: 所持金の差が約 C × P（バニラの C と、すぐ後の差額 C ×（P − 1））。財務の「建設」の線路の行に両方が入る。
4. 次の月の請求の行の末尾に `builds since the last bill: <件数>, charged <C の合計>, surcharge <差額の合計>` が出る。
5. `WARNING build: charged … by the build's costs, the balance went down by …` が出たら、costs と所持金の減りが合っていない。行をそのまま報告する（道路・線路だけの、所持金が動いた建設でだけ出る。駅を含む建設や、所持金が動かない町・AI・AoM 自身の建設では出ず、請求もしない）。

| 観察 | 意味 |
|---|---|
| 所持金の差が約 C × P | 効いている。 |
| 所持金の差が C のまま | 建設のイベントが来ていない、または costs が読めていない（報告する）。 |
| 約 C × P² | 二重に掛かっている（報告する）。 |

- 道路、橋、トンネル、踏切（線路と道路を交差させる）、信号を同じ建設で置いたときも同じ（どれも建設費に入っている）。
- **駅・車両基地など、建物を含む建設**には差額を付けない（建物の表で上がる）。線路付きの駅をオフ／オンで建て、費用が約 P 倍で、P² でないこと。
- プレビューに出る費用はバニラの額のまま（説明文に書いてある）。
- 町の建物を壊して道路を通す建設（`toRemove` に建物が入る）は差額なしになる。よくあるなら報告する（建物の撤去費が年代の表で上がっているか、別に見る）。
- 線路を引いたのに差額が財務の「道路」の建設の行に入っていたら、線路の見分け（`type` / `comp.roadType`）が効いていない（報告する。金額は合っている）。
- 建ててすぐ撤去してバニラが建設費を払い戻すとき、差額は戻らない。払い戻しの額を控えて報告する。
- 維持費は毎月の請求で物価に合わせている。財務の「線路」「道路」の維持費の行が P 倍に跳ねないこと。

## 2b. 毎月の請求が膨らまないこと（2026-11-16 の修正）
- 請求の行 `bill <暦の月>..<暦の月>:`（始まりと終わりが同じ暦の月なら `bill <暦の月>:`）に `own entries taken out: track …, road …, vehicle running …, vehicle maintenance …` が出る。ここは前の月の請求（上乗せ＋乗務員）の額とほぼ同じになる（経年劣化の請求は入らない）。`vehicle maintenance` は 0（整備費はバニラが運行費から出すので、上乗せを請求しない。bill.BILL_VMAINT）。`vehicle running` に入るのは乗務員の分だけ（運行費は車両の型の runningCosts に物価指数を書くので、上乗せを請求しない。D-20261124-05）。
- `nominal:` の `vehicle running …` には `(indexed in the models, no surcharge)` が付き、この額は物価指数込み（車両の型に書いた運行費と、経年劣化の請求）。同じ行の `running costs in the models x <係数> (<年>), rail passenger cars x <係数> (<年>): <両数> cars (<そのうち車庫> in a depot), about <額> a month over the price index alone …` の、前の係数がその年の物価指数、後の係数が 0.4 × 物価指数 + 0.6 × 人件費指数（旅客の鉄道車両、3c）であること（`not written yet` が続いたら報告する）。
- `nominal:` の額が月ごとにほぼ同じで、前の月の上乗せの額に引きずられて増えないこと（増えたら 2〜3 か月分の行を報告する）。
- トラム（TRAM）の行が道路の行と同じに読めているときは `(rows read once: TRAM = ROAD, billed under the latter)` が出る。財務の窓で「道路」と「トラム」の行が同じ数字かも見る。
- `WARNING bill …: nominal x3 or more against the last bill (…): surcharge … not billed this month` は保険が働いた印。行をそのまま報告する（その月は上乗せを請求せず、乗務員だけ請求する）。

## 2d. 乗務員の固定費: バス・トラック 0.4 倍、トラム 0.7 倍（D-20261216-09、倍率は D-20261216-17）
1 台の年額 = 設定 `fixed_cost` × 人件費指数 × 輸送手段の倍率。倍率は `core/price_index.lua` の `CREW_FACTOR`（`ROAD = 0.4`、`TRAM = 0.7`、表に無い輸送手段（鉄道・水運・航空）は 1。テストプレイで見て直す値）だけで決め、請求・統計タブ・transit_subsidy は `crewFactor` / `crewYear` を通して同じ額を使う。トラム（TRAM）は ROAD と別に数えて 0.7（馬のトラムも TRAM【ソース、tf3-kb vehicle.md】）。ROAD に数えられる車両は全部 0.4（馬車・トロリーバスも ROAD のはず【推測】。E1 で確認）。文（設定のツールチップ・機能の説明・経済のタブ・mod.io・要約）の「0.4倍」「0.7倍」は、単体テストが `CREW_FACTOR` と照らす。丸めは輸送手段ごとに 1 回（`round(台数 × fixed_cost ÷ 12 × W × 倍率 × 月数)`）なので、倍率 1 の輸送手段の額は直す前の式と 1 ドルも違わない。
- 請求の行 `bill <月>..<月>:` の乗務員の部分: `fixed: 9 vehicles (ROAD 4 x 0.4, RAIL 3 x 1, TRAM 2 x 0.7) = 6 vehicle-equivalents x 60,000 a year x <W> x <月数> month(s) = <額>`。台数 0 の輸送手段は出ない。額は輸送手段ごとに丸めた和なので、掛け算の結果と輸送手段の数ドルまで違うことがある。
- 帳簿: TRAM の乗務員は、財務の表が TRAM を ROAD の行で返すとき（`rows read once: TRAM = ROAD`）は ROAD の「車両の運行費」の行に入る（今までと同じ）。そのとき ROAD の行には乗務員の記帳が 2 つ（ROAD の分 = 0.4 倍、TRAM の分 = 0.7 倍）入る。bill_ring の種別は `crew` のまま。
- 倍率を読む（読むだけ）:
```
eval 'return require("hummer_age_of_mobility::/core/price_index.lua").CREW_FACTOR'
```
- 直近の請求の内訳（読むだけ）: 下の 3 節の `catalogue_price.readout()` の `last_bill` に、`fixed`（乗務員の総額）・`vehicles`（総台数）・`fixed_<輸送手段>`・`vehicles_<輸送手段>`（小文字。`fixed_road`・`vehicles_road`・`fixed_rail` … 台数 1 以上の輸送手段だけ）・`crew_factor_road`（0.4）・`crew_factor_tram`（0.7）・`months`（請求した月数）・`fixed_cost`（請求に使った設定の額）・`wage`（人件費指数）が入る。前の請求までと、この請求までの、ゲームの時計の月（`game_month` / `game_to_month`。2c 節）は、ここには入らない。`month_summary` の値で読む。
  - 道路・トラムの 1 台の額と鉄道の 1 台の額の比（E1）: `fixed_road / vehicles_road` ÷ `fixed_rail / vehicles_rail` = 0.4、`fixed_tram / vehicles_tram` ÷ 同じ = 0.7（丸めの差は 1 ドル × 台数まで）。
  - 倍率 1 の輸送手段が直す前と同じか（E2）: `fixed_rail == round(vehicles_rail × fixed_cost ÷ 12 × wage × months)`（`fixed_water`・`fixed_air` も同じ式。差 0）。
```
eval 'local b = require("hummer_age_of_mobility::/features/price_index/catalogue_price.lua").readout().last_bill; return b and { road = b.fixed_road and b.fixed_road / b.vehicles_road, tram = b.fixed_tram and b.fixed_tram / b.vehicles_tram, rail = b.fixed_rail and b.fixed_rail / b.vehicles_rail, rail_formula = b.vehicles_rail and math.floor(b.vehicles_rail * (b.fixed_cost / 12 * b.wage) * b.months + 0.5), b = b }'
```
- テレメトリ: `price_index.month_summary.v` に、上の `last_bill` と同じ `fixed_<輸送手段>`・`vehicles_<輸送手段>`・`crew_factor_road`・`crew_factor_tram`・`months`・`fixed_cost` が平らな数で入る（`Σ fixed_<輸送手段> = fixed`。`fixed_cost` は設定の額で、輸送手段ではないので和に入れない）。`game_month` / `game_to_month` はゲームの時計の月で、請求の月数はこの差（12 で止める前）。`cal_month` / `cal_to_month` は前の請求の時点と今の暦の月（year × 12 + 月 − 1）で、暦の速さ 1 以外では同じ月が続いたり月が飛んだりする。`fixed`・`vehicles` は今までどおり総額・総台数。路線への配り方を輸送手段ごとにするのはテレメトリの分析の側。

## 2c. 1回の請求がちょうど1か月分になること（2026-11-16 の修正）
以前は月が変わった直後の最初の見回りで財務表を読んでいた。月初めの記帳（バニラの維持費の半月分と、vehicle_aging の経年劣化の請求）がその読み取りより前に入る月と後に入る月があり、1回の請求が 0.5〜1.5 か月分に揺れていた（2046-11 → 2047-03 で track 16,820 / 33,640 / 50,460 / 16,820）。今は、ゲームの時計の月（121,750 ms）が始まって **7 日分（28,000 ms）** 過ぎた最初の見回りに、1 か月に 1 回読む（D-20261225-01）。暦の速さ 1 なら暦の 8 日ごろで、6〜11 日の間で動く。乗務員の固定費と維持費の上乗せを同じ回に請求する。
- 請求の行の末尾に `tables read on day 8 and day 9 | 1 month(s) of the game's clock (36..37)` のように、読んだ暦の日と、請求したゲームの時計の月の数が出る。月の数は、記帳が 1 か月以上遅れたときのほかは 1。
- 線路・道路の維持費は、バニラがゲームの時計で 60,000 ms（15 日）ごとに入れる【計測の値からの計算】。1 か月は 121,750 ms なので、ふつうは 2 回分、ときどき 3 回分が入る。
- 線路・道路を増やしたり減らしたりしていない月は、`nominal: track …, road …` が、3 回分の入る月のほかは同じ額になる（aom-long-12m なら track 33,640、road 257,076 前後）。`vehicle running` も毎月ほぼ同じ（8.4M → 11.3M → 19.7M → 3.0M のように揺れないこと）。
- 年をまたぐ月（12月 → 1月、1月 → 2月）も同じ額になる。`finance table not read` が出ないこと。
- 財務の窓の2月の列に、2回分の請求が入っていないこと（以前は2月だけ −204.8M）。
- `bill …: track and road upkeep x<比> a month against the last bill (…), tables read on day … and day …` は、線路と道路の維持費が前の月から 1.25 倍以上（または 0.8 倍以下）変わったときだけ出る。15 日分が 3 回入る月とその次の月にも出る（約 1.5 倍と 0.67 倍）。それ以外で、線路や道路を大きく増減していないのに出たら、前後の請求の行と一緒に報告する（請求はそのまま行う）。
- 新しいゲームや途中でオンにしたときは、ゲームの時計の月の 7 日分が過ぎるまで読まない（`starting point` の行もそのあとに出る）。セーブを月の途中から始めたときの最初の請求は1か月より短く、2回目から1か月分になる。
- **記帳の日の計測（`ledger probe` の行）**: ロードしてから、2つ後の暦の月の読み取りのあとに1回だけ出る。`ledger probe (from the load, the table at every look, own entries included): <年-月-日> track …, road …, vehicle running …; … | snapshots sent <年-月-日>, …`。見回りのたびに財務表を読み、行の額が動いた日を書いている（自分の請求も入る）。
  - 期待: 1日〜2日ごろに track・road の半月分と vehicle running（経年劣化の請求込み）、16日ごろに track・road の残りの半月分（どちらも月ごとに少しずつずれる）、8日ごろに自分の請求（上乗せ＋乗務員。vehicle running には乗務員だけ）。
  - 半月ごとでなく毎日少しずつ動いていたら、それも報告する（その場合も合計は保たれるが、毎月の額が数 % 揺れる）。

- **暦の速さ**: 請求はゲームの時計の月に 1 回で、暦の速さ（0〜4）によらない。速さ 0 では同じ暦の月の請求が続き（`bill 1953-04: …`）、0.25 では暦の 1 か月に約 4 回、4 では暦の約 4 か月に 1 回になる。どの速さでも、`fixed` ÷ `vehicle running`（運行費の回数をそろえたもの）が速さ 1 とほぼ同じこと。物価指数と人件費指数は、前の請求の時点の暦の年のもの。
- 表が読めない回（`finance table not read`）も乗務員は請求する。維持費の上乗せは次に読めた回に入る。
- **前の版のセーブ**: 読み込んだ最初の見回りで `ledger <暦の月>: an older version's save, crew billed up to <暦の月> = month <n> of the game's clock` が 1 回だけ出て、そのあとはふつうの請求になる。速さ 1 で保存したセーブなら、前の版の最後の請求から約 1 か月で次の請求が来る（ほかの速さで保存したセーブでは、最初の 1 回だけ間隔がずれる）。財務の表を年の列で持っていた版（0.9.x）のセーブでは、最初の請求が `finance table not read (no table read before to compare with), no surcharge` で、乗務員だけになる（その読み取りが基準になる）。

## 3. 車両（確認済みの点の再確認）
- 店の表示と購入の支払いが「名目 × P」（例: 1950年の american_post_coach は 48441 × 2.105 ≈ 101,961、難易度の購入費の倍率が 1 のとき）。
- 古い車両の売却額が今の価格から出ている（指数とともに上がる）。
- 毎月の請求の `vehicle maintenance`（車両の整備費）の額が、年替わりの前後で運行費（`vehicle running`）と同じ比で上がるか（整備費はバニラが運行費から出すので、物価指数は運行費の書き換えで入る。`(from the running costs, no surcharge)` が付く）。船で【計測】済み（aom_e2e_20261124/ab_vmaint）。列車やバスで比がずれたら、その輸送手段は整備費に指数が入っていない（報告する）。

## 3b. 信号の維持費
- 毎月の請求の行の `signal <額>` が `nominal:` の中に出て、財務の「信号」の行（線路の維持費の中）に上乗せが入る。

## 3c. 旅客の鉄道車両の運行費（D-20261201-13）
対象は、鉄道（carrier RAIL）の、旅客の定員がある車両（客車、気動車・電車の各両。旅客と貨物の両方を積めるものも入る）。運行費の 60% に人件費指数が掛かる: 運行費 = 名目 ×（0.4 × 物価指数 + 0.6 × 人件費指数）。機関車・貨車・ライトレール（RAIL で、トラムの transportMode を持つもの）・トラム・バス・船・飛行機は今までどおり 名目 × 物価指数。購入価格はどれも物価指数のまま。0.6 は `price_index/catalogue_price.lua` の `RAIL_PASS_WAGE_SHARE`（1 か所。AoM ウィンドウの行の {1} もここから）。

**見分け方**: 実行中に、ゲームスクリプトが `api.res.modelRep.get(id).metadata.transportVehicle` の `carrier`・`transportModes`（TransportMode の値の並び）・`compartments[].loadConfigs[].cargoEntry`（`capacity` と `cargoTypeSet` の `cargoClassesIncluded` / `cargoTypesIncluded` に PASSENGERS）を読む（バニラの車両の店 vehicle_store_util.tl と、ゲームスクリプトの availability_notifications.script.tl が同じ欄を読んでいる【ソース】）。読み込みの段（loadModel の modifier）にしなかったのは、modifier とゲームスクリプトが別の Lua の状態で、結果を渡す口がモデルそのものしかないため。どれかが読めない型は対象にしない（費用は前のまま）。運行費の書き換えは種類（kind）を 2 つに分けている: `running`（それ以外）と `running_pass`（旅客の鉄道車両）。状態にはそれぞれの係数が残る。

**ゲームで確認すること**（e2e）:
1. 読み込み直後の行 `catalogue prices <年> (after load): … | vehicle running costs N: … | rail passenger running costs x <係数> M: M written, 0 left, e.g. <名前> runningCosts <名目> -> <今の値>`。M が 0 なら見分けが効いていない（下の readout の `models` を見る）。
2. 購入の画面と車両ウィンドウの運行費: 客車・気動車・電車が「名目 × 係数」、機関車・貨車が「名目 × P」。
3. 貨物列車だけの試験用のセーブと、旅客列車だけのセーブで、財務の「車両の運行費」と「車両の整備費」の行を 1 か月読む。貨物だけのセーブは、この直しの前と同じ額であること。**整備費の行が貨物の側でも上がったら、作りを変える**（整備費はバニラが運行費の値から出す【計測、船・鉄道 2026-11-24】ので、旅客の車両の分だけ上がるはず【推測】）。
4. 年が変わったら `(from …)` の行の rail passenger の係数が新しい年の値になる（前の年の値に掛け重ねない）。

**読む口（読むだけ、D-20261130-15）**: リモート操作ツールの `eval`（`--write` なし）で
```
eval 'return require("hummer_age_of_mobility::/features/price_index/catalogue_price.lua").readout()'
```
返るもの: `share`（0.6）、`factor_rail_pass`・`factor_other`（ゲームスクリプトが記録した、いまの型に書いてある係数。この読み込みでまだ書いていなければ無い）、`running_pass` / `running` / `vehicle` ごとの `{ factor, year, thisLoad }`（thisLoad が false なら、この読み込みではまだ書いていない）、`models`（型の数: `rail_pass`、対象外の鉄道の理由ごとに `light rail`・`no seats`・`modes unread`、`other`）、`sample`（対象の型 1 つの `id`・`name`・いまの `runningCosts`）、`rail_pass_n`・`rail_pass_depot`（会社が持っている対象の両数と、そのうち車庫にいる両数）、`last_bill`（直近の請求の month_summary の値。乗務員の輸送手段ごとの額と台数は 2d 節）。状態が読めないときは `state` に理由が入り、型と両数だけ返る。この eval はまだゲームの中で動かしていない（e2e の最初に 1 回動かして、結果をここに書く）。

**テレメトリ**: `price_index.month_summary.v` に平らな数で `factor_rail_pass`・`factor_other`（請求のときに型に書いてあった係数。この読み込みで書いていなければ無い）、`rail_pass_n`（持っている対象の両数。車庫の車両も入る。ライトレールは入らない）、`rail_pass_extra`（月に増えた額の見積もり =（factor_rail_pass − factor_other）× 対象の名目の運行費 ÷ 12。車庫の車両・整備費の行・経年劣化の上乗せ・バニラの整備状態の補正は入らない）。

## 4. 読み込み直しで二重に掛からないこと
1. オンでロード、ログの e.g. の値を控える。
2. ゲームを再起動せずに同じセーブをもう一度ロードする。e.g. の名目と今の値が 1 と同じこと（名目が P 倍になっていたら、資源が読み込みで戻っていない）。
3. `the resources were not read again` が出たら、資源は読み込みで戻っていない（このときは二重には掛けていない）。報告する。
4. 続けて別のセーブ（違う年）もロードし、店の値段が「名目 × その年の P」であること（この場合は検出できないので、値で確かめる）。

## 5. 公道 MOD（Public Roads 6460963）と一緒に使うとき
- 車だけの道路は費用 0 なので、差額も地形工事の分だけになる。その MOD はバニラの請求額（地形工事）を返金し、この MOD の差額は返金しない。

## 6. オフ
- オフにしてロードし直すと名目に戻る（ログに `catalogue prices` の行が出ない）。同じロードの中では、書いた値が残る。

## 7. 銀行の借入の候補の額（D-20261216-03、追記 1）
新しく作られる借入の候補の額 = バニラの関数が返した額 × k を 100 万の単位に丸めたもの（最小 100 万）。k = 0.4 × P ÷ c、P = 物価指数（年ごとの一段）、c = バニラの年の係数 0.4 × 6^((年 − 1900) ÷ 120)（1900〜2020 年の外は端の値）。つまり額 = バニラの 1900 年の額 × P で、2020 年より後も P のまま上がる。利率・期間・口数・借りている借入は変えない。作りは `content/features/price_index/loans.lua` の頭のコメント。

k の値（単体テストと同じ式から）:

| インフレ | 1900 | 1950 | 1995 | 2020 | 2046 |
|---|---|---|---|---|---|
| なし | 1.000 | 0.474 | 0.242 | 0.167 | 0.167 |
| 低い | 1.000 | 0.689 | 0.492 | 0.409 | 0.496 |
| 普通 | 1.000 | 0.998 | 0.996 | 0.995 | 1.465 |
| 高い | 1.000 | 1.157 | 1.318 | 1.418 | 2.254 |
| とても高い | 1.000 | 1.340 | 1.743 | 2.018 | 3.464 |

**会社の収入での引き上げ**（D-20261216-21）: 上の額（= 物価指数の額）に、4 種類とも同じ m を掛ける。新しい候補の額 = バニラの額 × k × m を 100 万に丸める（最小 100 万）。m = max(1, T ÷ S)、T = `INCOME_SHARE`（0.5、`loans.lua` の定数。テストプレイで直す値）× 直近 12 か月の収入、S = 4 種類の範囲の中央の合計 × 0.4 × P = (7.5 + 20 + 40 + 50) 百万 × 0.4 × P = 47 百万 × P（範囲は `loans.lua` の `RANGES` に写してある。バニラの範囲は create 関数の中のリテラルで外から読めない）。直近 12 か月の収入 = `api.engine.util.finance.calcIncomeSince(いまの gameTime − getDefaultYearDuration(), getPlayer())`（0 より前にはさかのぼらない。バニラの実績のスクリプトと同じ口。輸送の収入で、補助金・借入は入らない）。収入が読めない（口が nil・呼んでエラー・数でない。口は `type()` で見分けず pcall で呼ぶ。エンジンの口は呼べる table で `type()` が "function" にならない【計測、本体 40464】。呼べない値はエラーになる）とき、0 以下のとき、T が S に届かないときは m = 1 で、物価指数の額と 1 円も変わらない。効くのは候補が作られるとき（新しいゲーム、半年たった候補の作り直し、借りたあとの空き枠）で、出ている候補と借りている借入は変えない。額に上限は置かない。m > 1 の間は k × m から P が消えるので、額はインフレの段によらない。4 種類の乱数（バニラのまま）で、合計は平均で収入の 50%、候補の作り直しのあとは振れて 77〜123% の間。新しいゲームの最初の 4 つの候補はバニラが種類を混ぜて作るので、もっと振れる（平均は同じ）。

**ログ**（読み込みのとき、オンなら 1 行）: `price_index: wrapped ::/game_mechanics/finance/loan.gs…: update and handleEvent -> hummer_age_of_mobility::/features/price_index/loan.script (loan offers follow the price index)`。出ないで `not wrapped … another mod's script …`（ほかの MOD が loan.gs を差し替えている）か `not wrapped …: cannot load …`（読み込みのときに loan_util かバニラの loan.script が引けなかった）が出たら、借入はバニラのまま。ゲームの最中の Lua の状態ごとの行（どれも 1 回だけ）: `cannot load ::/game_mechanics/finance/loan_util.tl`・`loan_util not wrapped`（その状態の候補はバニラの額）、`cannot load the vanilla loan update|handleEvent`（その状態で借入のスクリプトが動かない。60 秒ごとに読み直す。出たら報告）、`loan offers left as vanilla makes them: Inflation (USD) …`（Inflation (USD) が入っている）。`WARNING company income unreadable (…): loan offers at the price index's amounts`（会社の収入が読めず m = 1。理由が括弧に入る。出たら報告）、`no company income over the last 12 months yet: …`（収入がまだ 0 以下で m = 1。新しいゲームでは普通に出る）、`loan state empty at the update: vanilla's initNewGame run first`（initNewGame をバニラに渡せなかったので、最初の update の前に AoM が渡した。候補は作られ、印も付く）。借入のスクリプトのエラーは `vanilla loan script: ` で始まり、バニラの側のトレースバックが付く（AoM の包みを通っていても、AoM の不具合とは限らない）。

**読む口（読むだけ、D-20261130-15）**: リモート操作ツールの `eval`（`--write` なし。GUI でも `--gs` でもよい）で
```
eval 'return require("hummer_age_of_mobility::/features/price_index/loans.lua").inspect()'
```
返るもの: `year`・`level`（インフレの段 1〜5。nil は設定が読めず「普通」として扱っている）・`P`・`c`・`k`（いま候補を作ったら掛かる値）・`why`（k が出せない理由）、`on`（price_index がオンか。設定が読めなければ nil で `params = "unreadable"`）、`foreign`（Inflation (USD) が入っているときの理由）、`wrappedHere`（この eval の Lua の状態の loan_util に AoM の印があるか。GUI では普通 false、`--gs` ではその状態しだい）、`inside`（印の数。0 のはず）、`offers`・`obtained`（loan.gs の state の候補と借りている借入。1 つごとに `type`・`amount`・`percentage`・`months`・`birthDay`・`cooldownUntil`・`timesPaid`・`aomLoanFactor`・`aomVanillaAmount`・`aomIncomeFactor`・`usdInflation`）。state が読めないときは `state` に理由。AoM が額を変えた候補には `aomLoanFactor`（掛けた k）・`aomVanillaAmount`（バニラの額）・`aomIncomeFactor`（掛けた m。収入での引き上げの前に作られた候補には無い）が付き、`amount` = round(aomVanillaAmount × aomLoanFactor × aomIncomeFactor ÷ 100 万) × 100 万（最小 100 万。aomIncomeFactor が無ければ 1）。会社の収入の欄（いま候補を作ったら掛かる値）: `incomeShare`（INCOME_SHARE）、`income12`（`{ income = 直近 12 か月の収入, months = 何か月分か（始めて 1 年に満たなければ 12 より小さい） }`。読めないときは無く、`incomeWhy` に理由）、`target`（T）、`base`（S）、`m`。借りた借入（obtained）には、`aomLoanFactor`・`aomVanillaAmount`・`aomIncomeFactor` の 3 つは写らない（バニラの createNewObtainedLoan が写さない）。

**ゲームで確認すること**（e2e。試験用の新しいゲーム）:
- E1 インフレ「高い」・1950 年に始めた新しいゲームで、時間を進めずに inspect: (i) `year` = 1950、`level` = 4、(ii) `offers` の 4 つ全部に `aomLoanFactor` ≈ 1.157 と上の式どおりの `amount`。印が付かなければ、ログの `wrapped …loan.gs` の行と、`--gs` の inspect の `wrappedHere` を見る（行が出ていて印が無いなら、AoM の `::/` の ug_require とバニラの相対の ug_require が別の module の表になっている見込み【推測】）。year か level が違えば、そのまま記録する（initNewGame の時点で getYear・getModParams が読めない見込み【推測】）。
- E2 半年を越えて進め（`steps`）、作り直された候補（`birthDay` が新しい）にも印と、その年の k。
- E3 借りる・返す: 候補を inspect の `--gs` 側か読むだけの eval で読み、`eval --write` で `api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "Loan", "Obtain", {loan, loan}))`（loan は loan.gs の state の候補の表。1 番目の `.type` でその枠が空き枠になる。nil にすると空き枠の作り直しを通らない）。残高が `amount` だけ増え、財務の LOAN の行が同じ額、`obtained` に 1 つ増える。返済は `"Repay"` を `{loan, loan}`（loan は `obtained` の表、`id` で探される）。stdout に ERROR・traceback が無いこと。
- E4 price_index をオフにした新しいゲーム: ログに `wrapped …loan.gs` が無く、`offers` に `aomLoanFactor` が無く、額がバニラの範囲（1900 年なら 小 2〜4・中 6〜10・大 12〜20・特大 16〜24 百万）。
- E5 財務ウィンドウの借入のタブの frame（額の字がはみ出さない）。開く手段はゴールの変更の記録（夜間の OS の入力）。
- E6 収入での引き上げ（D-20261216-21、試験用のセーブで収入のある会社）: 半年進めて候補を作り直させ、`--gs` の inspect で 1 口ずつ `amount` = round(aomVanillaAmount × aomLoanFactor × aomIncomeFactor ÷ 100 万) × 100 万、`aomIncomeFactor` = max(1, income12.income × 0.5 ÷ base)（その時点の値）。`income12.income` を財務ウィンドウの収入（直近 12 か月）と並べる。額が数億以上の候補で E5 の frame。借りて残高がその額だけ増え、返済の記帳が出ること、ERROR なし。
