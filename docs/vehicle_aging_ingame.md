# vehicle_aging（車両の経年劣化）: ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'vehicle_aging' stdout.txt` でこの機能の行が出る。

耐用年数を過ぎた車両は、過ぎた年数 y（動力車の部品の平均、0.5 年きざみに切り上げ）に応じて、運行費が 1 + 0.03 × y 倍（上限なし、毎月の上乗せ請求）、公害が 10 年で ×2、騒音が 5 年で ×1.25 になり、公害と騒音はそこで止まる（D-20261215-07）。速さと快適さは変えない。騒音と公害の倍率は、自分で書き込まず、バニラの車両の倍率の表（base の `content/vehicle/vehicle_modifier.script.tl`）に、この機能の名前（`hummer_age_of_mobility.vehicle_aging`）の項目として載せる（イベント `VehicleModifier` / `ChangeModifier`）。バニラはランドマーク・ミッションの項目と足し合わせて書く（1 + Σ(値 − 1)。ランドマークの公害 0.8 とこの機能の 1.25 なら 1.05）。新しいゲームが前提（バニラの表はゲームの開始のときに購読する）。値は `model.RATES` の固定（`model.rates()` から読む 1 か所）。MOD 設定は機能のオン・オフだけで、前の版の 3 項目（運行費の最大倍率・騒音と公害の最大倍率・最大になるまでの年数）はやめた（2026-12-15 のユーザーの答え「A」）。古いセーブに残った設定の値は読まない。

| y（年） | 0.5 | 5 | 10 | 20 | 30 |
|---|---|---|---|---|---|
| 運行費 | ×1.015 | ×1.15 | ×1.3 | ×1.6 | ×1.9 |
| 公害 | ×1.05 | ×1.5 | ×2 | ×2 | ×2 |
| 騒音 | ×1.025 | ×1.25 | ×1.25 | ×1.25 | ×1.25 |
仕組みの説明は `content/features/vehicle_aging.lua` の先頭、計算は `content/features/vehicle_aging/model.lua`。

## 0. 準備
- 耐用年数を過ぎた車両がある、ある程度進んだセーブ（車両の窓の「年数」が耐用年数を超えているもの）を使う。無ければ、古い車両を1台残して何年か進める。
- 新しい車両も何台かあると比べやすい。
- ゲームは起動し直してからロードする（機能ファイルを足したので）。`[AgeOfMobility] game running … vehicle_aging=on` を確かめる。

## 0b. 外から読む口（ゲームを変えない。D-20261130-15）
テストプレイ中にも使える（何も送らず、何も書かない）。

- 車両ごと: リモート操作ツールの `eval`（`--write` なし）で
  ```
  eval 'return require("hummer_age_of_mobility::/features/vehicle_aging/readout.lua").readout(<車両の entity id>)'
  ```
  返るもの: `rates`（いまの値 `{ costPerYear, pollutionMax, pollutionYears, noiseMax, noiseYears }`）、`vehicle` = `{ entity, y, yRaw, entry = { n, p }, billed, cost, pollution, noise, now = { pollutionScale, noiseScale }, runningCost, charge, bar }`。
  - `y`・`yRaw`・`billed`: その月の最初の見回り（請求した回）で記録した y（切り上げ後）・生の平均・その車両の請求額。記録の無い車両（耐用年数の前で項目も無い）は nil。
  - `entry`: バニラの倍率の表に送ったこの機能の項目（n = 騒音、p = 公害）。無ければ nil。
  - `cost`・`pollution`・`noise`: 記録の y での 3 つの倍率（`model.rates`）。
  - `now`: 車両の今の modifiers（バニラが全部の項目を足して書いた値。ランドマークなどほかの項目も入る）。ほかの項目の無い車両なら `now.pollutionScale` = `entry.p`、`now.noiseScale` = `entry.n`。
  - `runningCost`・`charge`: いまの getRunningCost と、それと記録の y から出した月の請求額（round(|運行費| × (cost − 1) ÷ 12)）。同じ年のうちなら `charge` = `billed`（年が変わると物価指数で運行費が変わる）。
  - `bar`: 車両ウィンドウの「経年劣化」の棒（D-20261216-01）= `{ age, lifespan, ratio, full, vehicle = { index, model }, label, tooltip }`。ウィンドウの読み口（`vehicle_aging.read` = `F.gui.handleEvent` → `model.vehicleView`）を呼んで作るので、画面の棒と同じ値。`age` は年齢（年、切り捨て）、`lifespan` は耐用年数（年）、`ratio` は画面の棒の長さ（0〜1、0.01 きざみの切り捨て。耐用年数の前は 0.98 で止め、寿命後は 1。年齢 ÷ 耐用年数そのものではない）、`full` は寿命後（棒が満タン・黄色）、`vehicle` はどの部品の値か（編成の中の順番 `index` とモデル id `model`）、`label` は棒の字（例「28/35年」。言語はゲームの言語）、`tooltip` は棒のツールチップの文（D-20261216-15。言語はゲームの言語）。耐用年数の無い車両・読めない車両は nil。
  - 状態が読めないときは `state` に理由が入り、車両の `now`・`runningCost`・`bar` だけ返る。
- 全体: `readout()`（引数なし）で `month`・`last`・`summary`（month_summary.v）・`records`（記録のある車両の数）・`vehicles`（id の小さい順に 20 台まで、上と同じ形）。
- 車両ウィンドウが使う GUI の読み口 `vehicle_aging.read`（`api.gui.fireGuiScriptEvent("hummer_age_of_mobility", "vehicle_aging.read", { entity = <id> })`）も同じ数を返す: `aging`（セクションの中身）、`y`・`yRaw`（いまの値で計算し直したもの）、`cost`・`pollution`・`noise`、`charge`（いまの運行費での月の請求額）、`entry`、`billed`・`billedY`（記録の値）。読むだけの eval からは api.gui が見えないので、e2e では上の readout を使う。
- 上の eval は、まだゲームの中で動かしていない【推測: price_index の readout と同じ読み方】。e2e の最初に 1 回動かして、結果をここに書く。
- バニラの年数の表示（D-20261216-12、`content/features/vehicle_aging/age_display.lua`）: 車両ごとの `vehicle.display` = `{ vanilla, aom, used, why, text = { vanilla, aom }, remaining, react }`。
  - `vanilla` = `{ purchase, lifespan, index, model }`: バニラの規則（vehicle_util.tl `getMinPurchaseTimeAndLifespan`: いちばん古い部品、同じなら耐用年数の短い部品。耐用年数はモデルの値で、欠けた MOD の代わりの型も 1 秒などで数える）を写した `model.vanillaPart` の答え。差し替えないときにバニラが出す値。
  - `aom` = 同じ形: 差し替えた関数が返す部品（`model.displayPart`。棒と同じ部品で、`aom.index == bar.vehicle.index`）。動力車だけに絞れない編成（貨車・客車だけ、動力の分からない部品がある）・読めない車両は nil（バニラの値に戻る）。
  - `used` = `"aom"` か `"vanilla"`、`why` = バニラに戻した理由（`no powered part with a lifespan`／`powered unknown`／`not readable`）。
  - `text`: `api.engine.util.formatAge(purchase, 今)`（統計の車両の表・路線ウィンドウの年数の字と比べる）。`remaining`: 使う部品（`aom`、無ければ `vanilla`）の寿命の前なら `formatAge(今, purchase + lifespan)`（路線ウィンドウのツールチップの「… Remaining」）、寿命を過ぎていれば nil（「Lifetime Reached」）。formatAge が呼べなければ nil。
  - 差し替えが入っているか: react の状態は eval から読めないので、(1) ログ、(2) `react`。
    - ログ（読み込みのたび、GUI の準備で 1 行）: 包んだら `[AgeOfMobility] vehicle_aging: vanilla's vehicle ages follow the powered vehicles (<params|saved state>)`（括弧はオン・オフをどこで読めたか）。準備の時点でオフと読めたら包まず `… vanilla's vehicle ages left as vanilla's: off (<params|saved state>)`、そのほか包まなかったら `… left as vanilla's: <理由>`（`settings not readable`／`vehicle_util not loaded`／`function missing`／準備の中のエラーの文）。準備の時点でどちらでも読めなかったら、包んでおいて `… vanilla's vehicle ages: switch deferred (settings not readable yet; vanilla's ages until they are)` を 1 行。あとで決まったときに 1 行: `… vanilla's vehicle ages follow the powered vehicles (deferred, <params|saved state>)` か `… left as vanilla's: off (deferred, <params|saved state>)`。包んだ関数の中で失敗したら、種類（`parts`／`answer`）ごとに 1 回だけ `[AgeOfMobility] vehicle_aging: a vehicle's age shown as vanilla's after an error (<種類>): <エラー>`（その呼び出しはバニラの値）。
    - オン・オフの読み: GUI の準備で `api.engine.config.getModParams()` の AoM の項目から読む（項目が無い・空の表は「読めない」。初期設定のオンにしない）。読めなければ、AoM のゲームスクリプトの保存状態の `core.on.vehicle_aging`（コアがオン・オフを記録する所）を読む。どちらでも読めなければ、包んでおいてオン・オフを保留にする（deferred）。保留の間は、包んだ関数が呼ばれた 1 回目と、そのあと 200 回ごと（`age_display.RETRY_CALLS`）に、同じ順で読み直す。決まるまではバニラの答え。決まったら覚える（オン = 動力車の年数、オフ = 以後この読み込みの間ずっとバニラの関数）。
    - `react` = `{ installed, on, pending, deferred, source, reason, calls, aom, vanilla = { [理由] = 回数 }, errors, at }`: 車両ウィンドウの経年劣化のセクションが 2 秒ごとの読み（`vehicle_aging.read`）に載せて送る、react の状態の数（包んだか・いまオンか（保留中は nil）・保留中か・この読み込みの準備で保留にしたか・オン・オフをどこで読めたか（`params`／`saved state`、保留中は `deferred`）・包まなかった理由・呼ばれた回数・AoM の部品を返した回数・バニラに戻した回数（理由ごと。保留中は `pending`、オフは `off`）・失敗の回数）と、GUI スクリプトが受け取ったゲーム時刻 `at`。**読み込みのあと、車両ウィンドウを 1 回も開いていなければ nil**（開くだけでよい。ゲームを変える命令は要らない）。経年劣化がオフのときは GUI の側が動かないので nil（ログの `off` で見る）。`readout()`（引数なし）でも `display.react` に同じものが入る。
    - 【推測】読むだけの eval の Lua の状態が GUI スクリプト（`guiHandleEvent`）と同じでなければ、`react` はいつも nil になる。そのときは、読む口の問題として分けて記録する（包みが効いていないとは判定しない）。

### e2e で見るところ（ゴールの E1〜E3）
- E1: 耐用年数を過ぎた車両で `readout(<id>)` の `y` と `now.pollutionScale`・`now.noiseScale` が上の表のとおり（ほかの modifier の無い車両で、`now` = `pollution`・`noise`）。
- E2: 月をまたいで `billed` = round(`runningCost` × (`cost` − 1) ÷ 12)（= `charge`）。y が 10 年を超える車両で `cost` が 1.3 を超えている。財務の窓の請求は月の集計の `ageing bill` と同じ。
- E3: 車両ウィンドウのセクションが 3. の 2 のとおり。`readout(<id>).vehicle.bar.label` が棒の字と同じ。

### e2e で見るところ（バニラの年数の表示、D-20261216-12。計画の E1〜E8）
- 読む式（車両 V1 の id が 123 のとき）:
  ```
  eval 'local d = require("hummer_age_of_mobility::/features/vehicle_aging/readout.lua").readout(123).vehicle return { display = d.display, bar = d.bar }'
  eval 'return require("hummer_age_of_mobility::/features/vehicle_aging/readout.lua").readout().display'
  ```
- E0: 経年劣化オン（初期設定）で新しいゲームを始め、車両を 1 台、路線ウィンドウか統計の表に出したあと、ログに `follow the powered vehicles`（`(deferred, …)` で決まった場合を含む）が出て、`left as vanilla's` が 0 行。年数の字が `display.text.aom` と合う。
- E1: ログに `follow the powered vehicles` が読み込みごとに 1 行、`left as vanilla's` が 0 行。主の判定は、路線ウィンドウ・統計の車両の表の年数の字 = `display.text.aom`（≠ `display.text.vanilla`）。`display.react` は V1 の車両ウィンドウを開いたあとで `installed == true`・`on == true`。`react` が nil のときは読む口の問題として分けて記録する。
- E2: `display.aom.index == bar.vehicle.index`。
- E4（オフ）: ログに `left as vanilla's: off`。年数の字 = `display.text.vanilla`（`model.vanillaPart` の写しがバニラと合うことも見る）。
- E6: 貨車・客車だけの編成で `display.used == "vanilla"`、`display.react.vanilla` の数が 0 より大きい。

## 1. 月の集計（毎月1行）
- 月が変わると1行出る:
  `vehicle_aging: month <N> (<年>): <V> vehicles, <A> past their lifespan (years past <=5: …, <=10: …, <=20: …, >20: …) | modifier entries: <S> sent (<R> of them taken out), <u> of <e> entries from earlier months at 1 / 1 (sent again)[ (e.g. <id> (entry p x… n x…, <輸送手段>), …)][; <輸送手段> <id>: entry p x<公害> n x<騒音>, now p <公害> n <騒音>] | ageing bill <額> = RAIL …, ROAD … (<nominal か price index in it: …>) | running cost +3% a year, pollution x2 over 10 years, noise x1.25 over 5 years (<ms> ms a year)`
- 分布の区切りは y の年数で (0, 5]・(5, 10]・(10, 20]・20 年超（ちょうど 5 年・10 年・20 年は下の区切りに入る）。
- `S sent` は、項目の値（騒音か公害のどちらか）が変わった車両にだけ送った項目の数（`taken out` は外した数: 部品を買い替えた車両、代わりのモデルだけの車両）。同じ値は毎月は送らない。y が 0.5 年進むと送る。騒音が 5 年で止まったあとも公害が動く間は送り、10 年を超えると送らない（請求だけ続く）。
- `<u> of <e> entries from earlier months at 1 / 1`: 前の月までに項目を送った車両 e 台のうち、倍率が 1 / 1 のままの台数。u > 0 なら、バニラの表に項目が効いていない（新しいゲームでない、イベントが届かない、など）。その車両には項目を送り直す。毎月 u > 0 が続くなら、例の id を報告する。
- `; <輸送手段> <id>: entry p x… n x…, now p … n …`: 項目のある車両の1台目の、項目の値と今の倍率。ランドマークの無い町の近くなら now は entry と同じ。ランドマークの町の近くなら、足し算の値（例: 公害 0.8 の町で entry p 2 なら now p 1.8）。
- テレメトリの month_summary.v（D-20261215-07 で変えた）: 分布は `y05`・`y10`・`y20`・`y20plus`（前は `f025`〜`f100`）、値は `cost_per_year`・`pollution_max`・`pollution_years`・`noise_max`・`noise_years`（前は `maintenance_x`・`emissions_x`・`ramp_years`）。
- 前の版のセーブ（stateVersion 2、項目の値が 1 つの数）は、読み込んだあとの最初の update で新しい形（騒音・公害を別に）に移し、次の見回りで新しい値を送り直す（耐用年数の前に戻った車両の古い項目は外す）。
- 括弧の中は、price_index がオフなら `nominal`、オンなら `price index in it: getRunningCost holds it, price_index writes it into the models`（運行費は車両の型に物価指数込みで書かれ、この機能の請求にも物価指数が1回だけ入る）。
- 同じ月に2行出たら不具合（2行目は `the rest of the modifier entries sent` だけが正しい。1回の update で送るのは 200 台まで）。
- `failed: …`、`vehicles not read: …`、`ageing bill for … not sent` が出たら行をそのまま報告する。
- `month pass seconds` の行が出たら（1 秒以上かかった）、台数と一緒に報告する。

## 2. 最初の3か月だけ出る計測の行（`measure month`）
オンにしてから3回の月の集計のあとに、各3行出る。
1. `maintenanceState new (…) avg X over n, past lifespan avg Y over m`
   - バニラの整備状態が年齢で下がるかの確認。X と Y がほぼ同じなら、バニラの整備のペナルティは年齢に関係なく、この機能の倍率と二重にならない。Y が明らかに低ければ報告する（倍率を下げる検討が要る）。
2. `getRunningCost x vehicles = … a month; finance table vehicle running costs … a month (price_index's last bill, …) -> ratio R`
   - price_index がオンで1回以上請求した後に比が出る。財務表の額にはこの機能の前の月の請求も入っている（行に額を出している）。price_index は運行費を車両の型に物価指数込みで書くので、`getRunningCost` も財務表の運行費も物価指数込みの額になる（D-20261124-05）。この機能の請求を引いて R が 1 に近ければ、`getRunningCost` は財務表の運行費と同じ額（難易度などの補正と物価指数込み）で、請求の元として正しい。大きくずれていたら報告する。
3. `lifespans of the parts (years = …): P parts of M models with a lifespan; by part: min …, median …, max … years; years x parts: 15.0 x40 (e.g. …), 35.0 x200 (e.g. …) | placeholders of missing models (…): K parts: ::/placeholders/missing_rail_vehicle.mdl x3 (1 s), …`
   - 耐用年数の単位の確認。部品ごとの値（年 × 部品数、例のモデル名つき）が、車両の窓や車両の購入画面に出る耐用年数（年）と合っていれば正しい。2倍・半分などにずれていたら、ゲーム内の時間と暦の関係が想定と違う（報告する）。
   - 以前の行は「異なる値の中央値」で、`min 0.0 … max 684.5` は見つからないモデルの代わり（base の placeholders、耐用年数 1 s / 1e6 s）だった。今は別に数える。代わりのモデルの部品は経年の計算から外す（請求にも倍率にも入らない。代わりだけの車両は y = 0 で、前に付けた倍率は外す）。外された MOD の車両に、プレイヤーの責任でない最大の劣化が掛からないように。
   - 行の `(n of 3)` はその計測の何回目か（1〜3）。

## 3. 騒音・公害の倍率
1. 耐用年数を過ぎた車両の窓を開く。バニラの表示（状態のカードの近く、ModifiersWidget）に「公害 +x%」「騒音 +x%」が出る。
2. 状態のカードの下に「経年劣化」のセクション（見出しの横に AoM の札）。棒は、買った時から耐用年数までで満タンになる（D-20261216-01）。棒の字は「年齢/耐用年数 年」（例「28/35年」、年齢は切り捨て、耐用年数は小数 1 桁まで「20/22.5年」）。棒のツールチップは、耐用年数の前も後も同じ文で、過ぎたときのペナルティ（D-20261216-15）: 「耐用年数を過ぎると、ランニングコストが年に元の額の+3%ずつ上がり続け、（改行）公害は10年で+100%、騒音は5年で+25%まで増えます。」。動力のない車両を年数から外した編成（機関車＋貨車・客車など）だけ、次の行に「動力のない客車・貨車・付随車の年数は数えません。」。重連・全車が動力車の電車・1 両の車両・動力の分からない部品がある編成・貨車だけの編成では続かない。数字は `readout` の `rates` から作る（`bar.tooltip` で読める）。
   - 耐用年数の前: カードの中は棒 1 本だけ（バニラの青、!aom-aging-gauge）。ほかの文・印は無い。鉄道の車両でも「鉄道の車両は長持ちします」の行は出ない。年齢が耐用年数にちょうど並んだ間は、まだ満タンにしない（0.98）・青のまま。
   - 耐用年数の後（過ぎた最初の月から）: 1行目の右端に ⚙＋「+a%」（ランニングコストの上乗せ）・公害のアイコン＋「+b%」（公害の増加）・騒音のアイコン（バニラの `::/gui/entity_window/icons/symbol_noise.tga`）＋「+c%」（騒音の増加）を赤（negative）で並べる（「+c%」の右に空きが無いこと）。2行目は満タンの黄色の棒（字は年齢をそのまま「66/35年」。ただし字の年齢は耐用年数の切り上げより小さくしない: 耐用年数 17.5 年で年齢 17.6 年なら「18/17.5年」。`readout` の `bar.age` は切り捨ての年齢のまま）。3行目「買い替えると元に戻ります。」。a = 3 × y、b = 10 × min(y, 10)、c = 5 × min(y, 5)（%、四捨五入）。「N年（耐用年数 M年）」の行は無い。
   - 赤いアイコン（⚙・公害・騒音）に色が乗っていること（card_ui.css.lua !aom-negative-indicator ImageView）。寿命後の棒が黄色であること（!aom-aging-bar）、寿命前の棒が青いこと、どちらも棒がカードの横幅いっぱいに伸びること（短ければ報告）。棒のツールチップは、棒の字（「28/35年」）の上に `pointer` を乗せても出ること（バニラの ProgressDisplay は字の TextView にツールチップを付けないので、AoM が字を棒の上に重ねて同じ文を付けている。card_ui.lua `M.progress`）。棒の高さ・丸み・色・字の位置がバニラの棒と同じであること。乗らなければ報告する。混じった編成では、棒の年齢と耐用年数は、動力車のうち耐用年数がいちばん早く来る（過ぎた年数がいちばん長い）部品のもの（`readout` の `bar.vehicle`）。
3. 速さ（最高速度）の表示が変わっていないこと。
4. 車両の購入画面・路線の車両一覧で、その車両の公害・騒音の値が上がっていること（vehicle_store_util が modifiers を掛ける）。

## 4. ランドマークで倍率が消えないか、セーブ後も残るか
以前は、この機能が倍率を自分で書いていたので、バニラがランドマークの効果を書き直すたび（車両のいちばん近い町が変わるたび。灯台の町を出入りする船など）に消えていた（2046-11〜2047-03 の確認で、毎月 4〜10 隻の船が 1 / 1 に戻っていた）。今はバニラの表の項目なので、書き直しのたびに一緒に入る。
1. 耐用年数を過ぎた船と、ランドマーク（base の定義: 灯台は船の速さ ×1.2、自由の女神は船の公害 0.8）のある町を通る航路を用意する。
2. 何か月か進め、月の集計の `<u> of <e> entries from earlier months at 1 / 1` が 0 のままであること。
3. 船の窓の「公害 +x%」「騒音 +x%」が、町を出入りしても消えないこと。自由の女神の町の近くでは公害の値が下がり（足し算）、離れると戻ること。
4. セーブしてロードし直し、次の月の集計でも u が 0 のこと。

## 5. 維持費の請求
1. 財務の窓の「車両の運行費」（MAINTENANCE / VEHICLE、輸送手段ごと）に、月の集計の `ageing bill` の額が入る。
2. 物価指数がオンなら、getRunningCost が物価指数込みなので、この請求額にも物価指数が1回だけ入っている（price_index は運行費の行に上乗せしない。D-20261124-05）。翌月の price_index の請求の行（`price_index: bill …`）の `vehicle running` の額にはこの請求額も入るが、上乗せはかからない。
3. 車庫に入れた古い車両・止めた古い車両にも、今は上乗せを請求している（全車両を数える。price_index の乗務員費と同じ扱い）。バニラが車庫の中の車両に運行費をかけないなら、計測行の比（2.）がその分ずれる。車庫の中の古い車両の運行費（車両の窓の収支）が 0 かどうかを見て報告する（0 なら外す）。
4. AoM ウィンドウの「経済」タブの「車両の経年劣化と耐用年数」に、「耐用年数を過ぎた車両の運行費」の行が出る（台数と請求の額は、このタブには出ない）。

## 6. オフにしたとき
1. 設定で「車両の経年劣化」をオフにしてロードする。
2. `vehicle_aging: switched off: <n> vehicles' noise and pollution entries taken out` が1回出る。
3. 古い車両の窓から「公害 +x%」が消える（ランドマークの効果は残る）。この機能の行も出ない。
4. 月の集計と請求は出なくなる。

## 7. 買い替え・更新
- 古い車両を置き換える（買い替え・更新）と、次の月の集計でその車両は倍率が付かない状態に戻る。同じ車両のまま部品の購入時刻が新しくなったときは、項目を外すイベントが送られる（`(1 of them taken out)`）。新しい車両になったとき・売ったときは、古い車両の項目をバニラが消し、この機能の記録も消える。

## 8. 車両の耐用年数（vehicle_lifespans）
- ゲームを再起動してからロードする（読み込み時の変更）。ログに `vehicle_lifespans: RAIL lifespan 20.0 -> 35.0 years (first: ::/vehicle/...)` のような行が輸送手段ごとに1行ずつ出る（読み込みの Lua 状態の数だけ繰り返すことがある）。
- 車両の購入画面で、鉄道の車両の耐用年数が 35年（設定）、バス 15年になっているか。トラムの動力車はバニラのまま（多くは25年）。トラムの動力のない車両（客車・貨車・付随車）は鉄道と同じ年数（設定、初期設定 35年。ログの札は `TRAM unpowered`。鉄道の動力のない車両の札は `RAIL unpowered`）。トラックの 17.5〜20年、飛行機の 29年など、バニラの方が長い値は変わらない。
- 経年劣化がオフのとき、買ってある鉄道の車両の窓に「鉄道の車両は長持ちします（耐用年数 35年）」の1行だけが出るか（オンのときは出ない。耐用年数は「経年劣化」の棒の字に出る）。路線の窓の「年齢」の残りの年数も伸びているか。
- 計測行（2. の3行目）の年数の中央値と最大値が、上の値と合うか（単位の確認）。
- バニラが耐用年数を年齢の表示以外に使っているか（売却額・故障・通知など）は分かっていない。古い鉄道車両の売却額が変わったら報告する。
- ほかの MOD の車両は、名前が `<modId>::/` で始まるものとして見分けている。「バニラの車両だけ」にしたとき MOD の車両が変わらないか、ログの `(first: …)` の名前で確かめる。
