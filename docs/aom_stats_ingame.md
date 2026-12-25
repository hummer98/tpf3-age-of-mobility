# 統計のタブ（AoM ウィンドウ）— ゲーム内で確かめること

AoM ウィンドウの「統計」タブ（直近 12 か月の収支と費用の内訳）の値の元と、読み方です。値の元になる「請求の輪」、表の値の計算・読み手・読む口、タブの画面（下の「画面」）があります。

## 請求の輪（`content/core/bill_ring.lua`）

AoM が財務に送った記帳（journal）の額を、送ったときに覚えておくものです。AoM の記帳はバニラの行（「車両の運行費」など）に混ざって記帳され、ゲームの財務の表からは分けられないので、送った側で覚えます。

### 何が入るか

| 種類（`kind`） | 機能 | 財務の行 | 輸送手段 |
|---|---|---|---|
| `crew` | price_index（乗務員の固定費） | MAINTENANCE / VEHICLE | 編成の輸送手段 |
| `aging` | vehicle_aging（経年劣化の上乗せ） | MAINTENANCE / VEHICLE | 車両の輸送手段 |
| `track`・`street`・`signal` | price_index（線路・道路・信号の維持費の差額） | MAINTENANCE / INFRASTRUCTURE / TRACK・STREET・SIGNAL | 行の輸送手段 |
| `upgrades` | industry_upgrades（増産・公害対策・在庫の維持費と取り付けの費用） | MAINTENANCE / OTHER | なし（`OTHER`） |
| `subsidy` | transit_subsidy（公共交通の補助） | SUBSIDY | 補助の輸送手段 |

- 入らないもの: 線路・道路の建設費の差額（CONSTRUCTION）、産業の閉鎖・誘致（Type OTHER）。統計のタブは投資を入れないため。
- 送れなかった記帳（`sendCommand` が失敗した分）は入らない。
- TRAM は ROAD に入れる（財務の表にトラムの行が無い）。輸送手段の無い記帳は `OTHER`。
- **符号は記帳のまま**: 費用は負、収入（`subsidy`）は正。財務の表の行と同じ符号なので、「行 − 輪のその分」がそのままバニラの分になる（例: 車両の運行費 = VEHICLE の行 − `crew` − `aging`）。

### 列（月）

- 列 = `floor(gameTime / floor(getDefaultYearDuration() / 12))`。財務の表を `ChartConfig{ interval = floor(getDefaultYearDuration() / 12) }` で読んだときの月の列と同じ区切り。
- 記帳は送った時刻（`time = -1`）で入るので、輪も **送った時刻の列** に足す（請求の対象の月ではない。price_index の請求はゲームの時計の月ごと（速さ 1 では暦の 8 日ごろ）、vehicle_aging はゲームの月の初めに送る）。
- 13 列（今の列と、その前の 12 列）を残し、新しい列に入ると、13 列より古い列を捨てる。

### 置き場

セーブの AoM の state の `core.ring`（`core.perf` の隣）:

```lua
core.ring = { v = 1, start = <最初の記帳の列>,
  cols = { ["<列>"] = { [輸送手段] = { [種類] = 額 } } } }
```

- `v` が違う輪（形を変えたとき）は空から始め直す。`core.ring` の無いセーブは、最初の記帳で空から始まる。
- 輪はコアのもので、どの機能がオフでも残る（オフの機能の分は増えないだけ）。

### 読み方

ゲームスクリプトと GUI の `ctx.ring`（`core/dispatch.lua` が渡す）:

| 口 | 返すもの |
|---|---|
| `ctx.ring.read()` | 輪の写し（変えても保存されない）。何も記帳していない・state が読めない・形が古いときは nil。呼ぶたびに写すので、GUI では毎フレーム呼ばない |
| `ctx.ring.now()` | 今の列（時計が読めなければ nil） |
| `ctx.ring.add(carrier, kind, amount)` | ゲームスクリプトだけ（GUI では何もしない）。機能は直接呼ばず `bill_ring.note(ctx, ...)` を使う |

`bill_ring` の読むだけの関数（輪の写しを渡す。どれも nil・空でも落ちず 0 を返す）:

| 関数 | 返すもの |
|---|---|
| `at(ring, col, carrier, kind)` | 1 列の額。`carrier`・`kind` が nil なら全部の和。`carrier = "TRAM"` は ROAD を読む |
| `sum(ring, from, to, carrier, kind)` | 列 from〜to（両端を含む）の和 |
| `recent(ring, nowCol[, n])` | 今の列（月の途中）を除いた直近 n 列の和: `{ n, from, to, by = { [輸送手段] = { [種類] = 額 } }, kinds = { [種類] = 額 }, total }`。n を省くと輪の列の数（輪ができて 12 か月たつまでは 12 より少ない）。財務の表の列の数を渡すと、表の行と同じ月を足す。輪の始まり（最初の記帳の列）は財務の表の始まりより遅いことがある（price_index の最初の請求は 2 か月目）ので、**表と並べるときは n に表の列の数を必ず渡す** |
| `pick(res, carrier, kind)` | `recent` の結果から、輸送手段と種類で引く |

例（GUI で直近 12 か月の鉄道の乗務員の固定費）:

```lua
local billRing = require "hummer_age_of_mobility::/core/bill_ring.lua"
local res = billRing.recent(ctx.ring.read(), ctx.ring.now(), 12)
local crew = billRing.pick(res, "RAIL", "crew")   -- 負（費用）
```

### ゲームで確かめること

- 輪の `crew`・`aging` の列の和が、AoM のログの請求の行（price_index の `bill ...`、vehicle_aging の `month N: ...`）の和と合う（輪が入ってからの月で）。
- 記帳が送った時刻の列に入る: 財務の表の月の列の VEHICLE の行と、輪の同じ列の `crew` ＋ `aging` を照らす。

## 表の値（`content/features/aom_window/stats.lua`・`stats_live.lua`・`stats_readout.lua`）

- `stats.lua`: 純な計算（ゲームの API を呼ばない）。財務の表の月の列・輪・路線の値・指数から、上のカードと 3 つの表の値を作る（`stats.build`）。金額の形は `stats.money(v, lang[, plus])`（ja「4.12 億」「1,508 万」、en "$412M"・"$15.1M"・"$966K"、負は先頭に「−」U+2212）。
- `stats_live.lua`: GUI の読み手。**タブが閉じている間は何も読まない**。開いている間は、開いたときと月の列が進んだときに、財務の表（`ChartConfig{interval = floor(getDefaultYearDuration()/12), count = 13}`）と車両の数を 1 回読み、路線を 1 フレームに 15 本ずつ読む（読み終わるまで表 3 は `status = "pending"`）。AoM ウィンドウの gui.update から毎フレーム呼ばれる。「前の 12 か月」は、同じ財務の表を `count = 25` で、路線を読み終わったあとの別のフレームで 1 回だけ読み、月の列が進むまで覚えておく（タブを閉じても残す。過ぎた月は変わらず、25 列は 13 列より重いため）。N < 12 の間は読まない。読めなければログに `statistics: the 12 months before could not be read: <理由>` を 1 回出し、月の列が進むまで読み直さない（ほかの表はそのまま出る）。13 列の読み（財務の表）が失敗した月も、25 列は読まないので、「前の 12 か月」は次の月の列に進むまで出ない。1 フレームの読みが 30 ms を超えたら、ログに `aom_window: stats read ms <ms> > 30: <何を読んだか>` を 1 回（GUI の Lua の状態ごと）。時間は perf_meter に `aom_window` / `stats` で載る（同じ時間は外側の `aom_window` の GUI の update にも入っているので、足し合わせない）。
  - タブの開閉は画面（段 3）が `stats_live.setOpen(true|false)` で知らせる。表の値は `stats_live.snapshot(stats_live.ctxSource(ctx))`（タブを開いて 1 フレームたつまでは nil）。呼ぶたびに輪を写して全部を作り直すので、毎フレームは呼ばない（値が変わるのは、財務の表か路線を読んだフレームだけ）。画面が描いた値は `stats_live.setShown(values, at)` で読む口に渡す。

### 期間

- 財務の表の列は 13 本（最後は今の月の途中）。最後の列を除いた直近 N 本（N ≤ 12）を足す。列が 13 本に満たない間は N = 列の数 − 1、今の月だけなら N = 0（値なし。表 3 も路線を読まず `none`）。輪も同じ N 本（`billRing.recent(ring, nowCol, N)`）。
- 新しい月の列は、その月の最初の記帳まで出ないことがある（月の 1 日に列が無かった記録がある）。最後の列の見出し（`M/YY`。月は 0 で埋めない、例 "1/00"・"10/46"【計測、テレメトリの記録】。数にして比べる）が今の列の月でなく前の月なら（`finance.current = false`）、全部の列を済んだ月として最後の N 本を足し（輪と同じ月になる）、タブを開いている間は 60 フレームごとに読み直して、列が出たら普通の読み方に戻る。今の列の月は、列の真ん中の時刻の暦の日付から作る（列の区切りは暦の月と 0〜2 日ずれるため）。始めの 12 か月で、列が出て N が変わったときは、路線も新しい区間で読み直す。
- 前の 12 か月（`stats.build` の `prev = { from, to, sums, t1 }`）: 済んだ月が 24 か月分そろったときだけ（今の月の列があれば 25 列、`current = false` なら 24 列）。列の番号は `nowCol − 24`〜`nowCol − 13`。1 か月でも足りなければ nil で、画面は「前の 12 か月」の行を出さない。費用は一般の行と利息も含む、財務の表の行だけから出す（輪は 13 列しか無いので使わない）。
- 路線の `calculateBalance({line}, from, to, true[, 種類])` の区間は `from = (今の列 − N) × 月の ms`、`to = 今の列 × 月の ms`（整数）。

### カードと表（`stats.build` の返す形。符号: 費用は正の額、収支 = 収入 − 費用 ＋ 助成金）

| 表 | 欄 |
|---|---|
| `card[選択肢]`（上のカード） | `income`・`cost`・`subsidy`・`balance`（`all` は `t1.total`、輸送手段は `t1` のその行と同じ値）・`aom`（AoM の費用 = `t2` の AoM の札の行の和）・`aomShare`（費用に占める割合。費用 0 なら nil）・`aomPct`（画面に出す %。`t2` の AoM の札の行の `pct` の和。内訳の足し算と合わせるためで、`aomShare` を丸めた値と 1〜2 ずれることがある。費用 0 なら nil）・`prev = { income, cost, subsidy, balance }`（前の 12 か月。無いときは nil。その期間に値の無い輸送手段は 0）。値が無ければ `none = true` |
| `t1`（輸送手段ごとの収支） | `rows`: 値のある輸送手段（RAIL・ROAD・WATER・AIR の順）、そのあとに `carrier = "OTHER"`（画面は「産業・倉庫など」= 輸送手段の付かない INCOME・MAINTENANCE の全部）、`carrier = "INTEREST"`（融資利息）、`carrier = "SUBSIDY"`（助成金 = 輸送手段の付かない SUBSIDY。バニラの助成金はここに入る。`subsidy` と `balance` だけで、棒も無い）。どれも 0 なら行を出さない。欄は `income`（INCOME の行）・`cost`（MAINTENANCE の行の全部）・`subsidy`（SUBSIDY の行。AoM の公共交通の補助もここに記帳される。TRAM は ROAD に）・`balance`・`incomeBar`・`costBar`（行の収入と費用のうち最大のものに対する割合、0〜1）・`ringSubsidy`（輪の subsidy。行の `subsidy` と照らす用）。OTHER・INTEREST・SUBSIDY の行に無い欄は nil（画面は「—」）。`total` は行の和 = 会社の全部（行が無ければ `none = true`）。`hasSubsidy` = 値のある輸送手段のどれかの助成金が 0 でない（画面はこのときだけ助成金の列を出す）。`options` = 値のある輸送手段（値がある = その輸送手段の INCOME か MAINTENANCE の行のどれかが N 本の間に 0 でない。補助金・建設・購入・その他の行だけの輸送手段は値なし） |
| `t2[選択肢]`（費用の内訳） | 選択肢は `all` と `t1.options`。`rows`（大きい順、0 の行は出さない）: `key`（running・crew・aging・vmaint・infra・stations・upgrades・interest）・`amount`・`aom`（AoM の札）・`share`・`pct`（整数の %。どの行も費用（正）なら、切り捨ててから、端数の大きい行に 1 ずつ足して、合計を 100 にする。戻り（負）の行があれば、行ごとの四捨五入）・`bar`（額 ÷ 最大の額）。crew の行は `vehicles`（その選択肢の今の車両の数）と `perVehicleYear`（今の 1 台の年額。倍率 1 の額）、`parts`（ツールチップの元。`{ group = "road" | "tram" | "other", vehicles, perVehicleYear }` の並び。台数 0 の組は出さない）も。aging の行は `pastLife`（耐用年数を過ぎた車両の数。`all` のときだけ）も。`total`・`aom`（AoM の行の和）。running = VEHICLE の行 − 輪の crew − aging。stations = INFRASTRUCTURE の TRACK・STREET・SIGNAL 以外 ＋ upgrades でない MAINTENANCE / OTHER。`all` は一般の行も入れる。upgrades と interest は `all` のときだけ |
| `t3[選択肢]`（路線） | `status`（pending・none・failed（読めた路線が無く、読めなかった路線がある）・ready）・`count`・`failed`（calculateBalance が読めず外した路線の数。`snapshot.linesFailed` は全体の数）・`losing`（収支が負の路線、悪い順に 5 本まで）・`losingCount`・`losingTotal`（負の路線の全部の本数と収支の和）・`top`（収支が 0 以上の路線、大きい順に 5 本まで）。両方に出る路線は無い。行: `id`・`name`・`carrier`（最初の車両の。TRAM のまま）・`key`（TRAM → ROAD）・`vehicles`・`income`・`vanillaCost`・`crewYear`（その路線の 1 台の年額 = `t4.crewYearBy[carrier]`。carrier が無い・知らない路線は倍率 1 の額）・`crew`（今の車両の数 × `crewYear` × N ÷ 12。バスの路線は 0.4 倍、トラムの路線は 0.7 倍）・`aging`（車両の今月の経年劣化の請求の和 × N）・`cost`・`balance`。車両 0 の路線は出さない |
| `t4`（今の指数と車両。画面には出さない。読む口で照らすために残す） | `price`・`wage`（今の年の指数。price_index が off なら nil）・`crewYear`（fixed_cost × 人件費指数 = 倍率 1 の額。off なら nil）・`crewYearBy`（輸送手段ごとの 1 台の年額 `{ ROAD, RAIL, TRAM, WATER, AIR, OTHER }`。= fixed_cost × 人件費指数 × `core/price_index.lua` の `crewFactor`。ROAD は 0.4 倍、TRAM は 0.7 倍。off なら nil）・`vehicles = { total, by = { 輸送手段 = 数 } }`（TRAM は ROAD に）・`pastLife`（vehicle_aging の最後の月の、耐用年数を過ぎた車両の数。off なら nil） |

- 関係: `t2[選択肢].total` = `card[選択肢].cost` = `t1` の合計（`all`）またはその行の `cost`。
- TRAM: 財務の表で TRAM の行が ROAD の行と 1 単位まで同じ（またはジャーナルの値が同じ）なら別名として 1 回だけ読み（`finance.alias = { TRAM = "ROAD" }`）、違えば ROAD に足す。

## 読む口（`stats_readout.lua`、読むだけの eval から）

```
eval 'return require("hummer_age_of_mobility::/features/aom_window/stats_readout.lua").readout({ lines = false })'
```

| 呼び方 | 返すもの |
|---|---|
| `readout({ lines = false })` | 路線を読まない形。テストプレイ中はこれか下の `readout(<路線>)` を使う |
| `readout()` | 全部。**全路線をその場で 1 回で読む**（路線 1 本につき calculateBalance 3 回。路線 200 本で数百 ms 引っかかることがある【推測、測っていない】） |
| `readout(<路線の id>)` | その路線: `row`（表 3 と同じ計算）・`line`（読んだ値）・`vehicles`（車両ごとの calculateBalance の全部・VEHICLE・VEHICLE_MAINTENANCE と今月の経年劣化の請求）・`n`・`from`・`to`・`crewYear`・`crewYearBy`（`row.crewYear` がその路線に使った額） |

`readout()` の欄: `period`（`n`・`columns`・`nowCol`・`from`・`to` = 足した列の番号）、`finance`（`header`・`columns`・`alias`・`sums` = N 本の和を輸送手段 × 種類と `interest`）、`prev`（前の 12 か月: `columns`・`header` = 25 列で読んだ表、`from`・`to`・`sums`・`t1`（表 1 と同じ形。24 か月そろわなければ nil）・`why`（読めなかった理由））、`ring`（輪の N 本の和。`billRing.recent` の形）、`tables`（`options`・`card`・`t1`・`t2`・`t3`・`t4`。上の表。産業・倉庫などと融資利息と助成金は `t1.rows` の `carrier` が `OTHER`・`INTEREST`・`SUBSIDY` の行、赤字の本数と合計は `t3.all.losingCount`・`losingTotal`）、`lines`（読んだ路線の生の値）、`check`（下）、`shown`・`shownAt`（画面が最後に描いた値と、そのときの `getApplicationTime`。下の「画面」。タブを開いて最初の読み込みまでは nil）、`live`（GUI のスクリプトの読み手の状態。共有の表に置いたもので、eval の環境からも読める: `open`・`linesRead`／`linesTotal`・`linesFailed`・`readAt`（最後に読んだ `getApplicationTime`）・`maxMs`（1 フレームの最大の ms）・`prevCol`・`prevColumns`・`prevMs`・`prevWhy`（前の 12 か月を読んだ列、返った列の数、そのフレームの ms、読めなかった理由）・`pending`・`version` など。読み手がまだ動いていなければ、この eval の環境の写しの状態）、`state`（セーブの state が読めなかった理由）、`why`（財務の表が読めなかった理由）。

- AoM ウィンドウが off でも、state が空でも落ちない（そのとき輪・経年劣化の値は無い）。price_index・vehicle_aging の on／off と fixed_cost は mod の設定から読む。
- `check`（照らし合わせ）: `t1CostMinusRows`（表 1 の費用の合計 − 財務の表の MAINTENANCE の全部の行と利息。0 になるはず）、`t2Gap`（`all` の表 2 − 表 1 の費用の合計。0 になるはず）、`generalMaintOther`（一般の MAINTENANCE / OTHER の行。−upgrades と同じになるはず。ほかの MOD が使うとずれる）、`subsidyRing`・`subsidyRows`（輪の subsidy と SUBSIDY の行）、`vehicleRows`・`crewRing`・`agingRing`（輸送手段ごとの VEHICLE の行と輪。全車両の calculateBalance(VEHICLE) と照らす）、`lineIncome`（読んだ路線の収入の和を輸送手段ごとに。表 1 の収入と照らす）、`linesFailed`（calculateBalance が読めず表 3 から外した路線の数）。

### ゲームで確認すること（e2e）

- 財務の表を月の列・13 本で読める（【計測】2026-12-15、ユーザーのゲームの読むだけの eval で 13 列）。一般の行が `foreach_transport(Carrier.OTHER)` で読めるか【推測】。
- 利息 `fd.interest` は 0 以下の数（費用と同じ負）【計測: テレメトリの記録の finance.interest、min −139,527・max 0、1,719 行】。表 2 では正の費用に直す。
- 月の 1 日ごろ（新しい列がまだ無いとき）に読んで、`finance.current = false` になり、表の値が輪と同じ月で合うか。
- 路線の収入 = calculateBalance の全部 − VEHICLE − VEHICLE_MAINTENANCE で分けられるか（調べの M4）。
- 路線の区間の端: 財務の表の月の列が `[列 × 月の ms, (列 + 1) × 月の ms)` か【推測】。
- 財務の表が `count = 25` で 25 列返り、そのフレーム（`live.prevMs`）が 30 ms 以下か【推測】。超えたら「前の 12 か月」の扱いを決め直す。
- 1 フレーム 15 路線で 30 ms 以下か（E5。超えたら `stats_live.LINES_PER_FRAME` を下げる）。

## 画面（`stats_view.lua`・`stats_ui.lua`、ウィンドウの配線は `aom_window.lua`・`window.script.lua`）

- AoM ウィンドウは 1240 幅。統計のタブだけがその幅を使い、ほかのタブ（はじめに・About も）は 1100 幅のときの列のまま左に寄る（右は空き）。スクロールの枠はウィンドウの幅で、スクロールバーは右端。
- 並び（2026-12-25 から）: いちばん上に全幅（1176）のカード（収支・収入・費用・AoM の費用と、右端に絞り込みの ComboBox）。その下に、左に表 1・右に表 2。その下に、左に赤字の路線・右に収支の高い路線。
- カード: 題・値・灰色の行（「前の 12 か月 …」「費用の N%」、その下に「ほかに助成金 …」）を、4 つの枠を通した行ごとに並べる（題が折り返しても、収支だけ字が大きくても、数が 1 本の線にそろう）。「前の 12 か月」の行は、en・it・nl・pt_BR では額の前で改行する（`stats_view.PREV_BREAK`。1 行に入らないとき、ゲームが符号と「$」の間で折り返すため。読む口の `shown.card` の `sub` にも改行が入る）。どの枠にも出すものが無い行は出さない。「ほかに助成金」は助成金が 0 でないときだけ（収支 = 収入 − 費用 ＋ 助成金 なので）。
- 表 1: 名前・棒 2 本（上が収入の青、下が費用の灰）・収入・費用・（助成金）・収支。棒の見出しは凡例。正負の色は収支だけ。助成金の列は、輸送手段の付いた助成金があるとき（`hasSubsidy`。公共交通の補助がオンのとき）だけ。輸送手段の付かないバニラの助成金は「助成金」の行（収支に +額、棒は無し）で、列が出ているときは列にも同じ額を書く。合計の行に棒は無い。
- 表 2: 見出しと合計の行は無い（合計はカードの費用）。名前の下の灰色の行に、乗務員は車両の数、経年劣化は耐用年数を過ぎた車両の数（「すべて」のときだけ）。
- 表 3 の列: 路線・輸送手段（バニラのアイコン 24 × 24。名前はツールチップで、道路とトラムは別の語。見出しは空）・車両・収入・費用・収支・ボタン。赤字の路線の題は「（赤字の本数 / 全部の本数、計 …）」。0 本・集計中・路線なし・読めないときは、数の無い題と 1 行だけ。
- 列の幅（13 言語の訳と金額が大きい字で入るように、文の幅の計算から決めた、2026-12-25。ゲームの画面では未確認）: 2 列は 584 ずつ。表 1 は名前 139・金額 106・収支 110・棒は残り（69）。表 2 は金額 107・割合 54・棒 70・名前は残り。**助成金の列があるときは、上の段だけ 688 と 480 に分ける**（4 つ目の金額が 584 には入らないため。バニラの助成金だけのゲームでは 584 ずつのまま）。表 3 の数の列は、言語と字の大きさごとの幅（`window.css.lua` の `ST.T3_LANG`、class `aom-stat-t3-<列>-<言語>`）で、路線の名前は残り（大きい字でロシア語 100〜中国語 226）で折り返す。列のすき間は 4、車両の列の右だけ 12（「1」と「8,593 万」が 1 つの数に読めたため）。例外（切れることがある）: スペイン語・ロシア語の大きい字の 10 億 $ 以上は、符号付きで約 116 になり、表 1 の収支の 110 を超える。表 3 では、この 2 言語の 10 億 $ 以上（丸めて 10 億と書く額も）のセルだけ、字を 1 段小さく（annotation）し、スペイン語は百万の単位で書く（「1.420 M $」）。これで 99.9 億 $ まで列に入る（`stats.lineMoney`。100 億 $ 以上のスペイン語は入らない）。表 3 の列の幅は、ほかの言語でも 10 億 $ を計算に入れていない。
- 期間のタグ（「（直近 N か月）」、12 か月たまったあとは「（直近 12 か月）」）: カードの収支の題にいつも付け、表 1・表 2 の題には付けない。表 3 の題には N < 12 のときだけ付ける。N = 0 はタグ無しで値は「—」。
- 路線の calculateBalance が読めなかった路線は表 3 から外す（0 を並べない）。ログに `statistics: <数> of <数> lines' balance could not be read: left out of the table` を 1 回（GUI の Lua の状態ごと）。全部の路線が読めなければ表 3 は「—」（`status = "failed"`）。
- 今の月の列がまだ無い間の財務の表の読み直しは、読んだ値が変わったときだけ表を作り直す。
- 表 3 の行のボタンは `selectEntity`（`stack = true`）で路線ウィンドウを AoM ウィンドウの上に開く（AoM ウィンドウは閉じない）。
- 読み手が動くのは、ウィンドウがこのタブで開いている間だけ（`aom_window.stats` で GUI のスクリプトに伝える）。表を作り直すのは読み手が新しい値を読んだとき（`stats_live.version`）だけで、そのとき react に `aom_window.stats_ready` を送って描き直す。
- 絞り込みは、ウィンドウが開いている間だけ覚える（閉じると「すべて」に戻る。セーブには残さない）。
- 描いた値は `stats_live.setShown` に渡し、`readout().shown` で読める: `filter`・`n`・`period`・`options`・`t1`・`card`・`t2`・`t3`（この 3 つは選んだ輸送手段の分）。どれも画面の文字のまま（金額は `stats.money` の形、表 3 は `stats.lineMoney` の形で、小さい字にした額は行の `small.income`・`small.cost`・`small.balance` が true、色は `cls`・`balanceCls` の `pos`／`neg`、棒は `incomeBar`・`costBar`・`bar` の 0〜1）。

### 試験用のイベント（GUI、`dev_tests` がオンのときだけ。オフのときは断る）

| イベント | 引数 | すること |
|---|---|---|
| `aom_window.show` | `{"tab":"stats"}` | 統計のタブでウィンドウを開く（既存の試験用の表示） |
| `aom_window.stats_filter` | `{"filter":"all"}`（`"ROAD"`・`"RAIL"`・`"WATER"`・`"AIR"`） | 絞り込みを選ぶ。選べるものに無い値は選ばない |
| `aom_window.stats_line` | `{"list":"losing","row":1}`（`list` は `"losing"`／`"top"`。省くと `"top"`。ほかの名前は断る） | 表 3 のその行のボタンを押す（今の絞り込みの表） |

- どれもログに 1 行出す: `[AgeOfMobility] aom_window: test statistics: filter RAIL chosen (options: all, ROAD, RAIL)`、`… line button top 1 pressed: line <id> <名前> (filter all), selectEntity sent`、開いていないとき・行が無いときは `… not chosen` ／ `… not pressed: …`。
- 結果は `readout({ lines = false }).shown`（描いた値、`filter`）と、路線ウィンドウが開いたこと（`frame`）で見る。

### ゲームで確認すること（画面の e2e）

- 1240 幅で、ほかのタブの文・表・バナーが前と同じ位置（左の列）に出て、右が空く【推測: ScrollArea が中身の maxSize を守るか】。
- 統計のタブの表がカードからはみ出さず、字が切れない（英語・独語・露語と、大きい字の設定でも。助成金の列があるときの 688 と 480 の形も）。
- ComboBox の閉じた表示が、選んだものに合う（選べるものが変わったときも）。
- 表 3 のボタンで路線ウィンドウが開き、AoM ウィンドウが残る。アイコン（`line_vehicle_manager.tga`）が出る。
- ProgressBar の色（収入は青、費用は灰）と、長さが割合に合う。高さ 6 の棒の端の形（バニラの ProgressBar は高さ 20 用の角の画像を使う【ソース】）。地が見えない。
- カードの 4 つの数が 1 本の線にそろい、枠の間の縦線が切れない。
- 輸送手段のアイコンが出て、ツールチップに名前が出る。折り返した路線名の行で、ボタンが縦の中央にある。

## 乗務員の固定費: バス・トラック 0.4 倍、トラム 0.7 倍（D-20261216-09、倍率は D-20261216-17）
- 画面: 表 2 の乗務員の額のツールチップは `parts`（`group` = road・tram・other、この順）から「今：バス・トラック 1 台 年 … × … 台、トラム 1 台 年 … × … 台、ほか 1 台 年 … × … 台」（台数 0 の組は出さない。「道路」の選択肢はバス・トラックとトラムの 2 組。組が 1 つだけの選択肢（鉄道だけ、トラムの無い道路など）は「今：1 台 年 … × … 台」）。
- 読む口（読むだけ）:
```
eval 'local r = require("hummer_age_of_mobility::/features/aom_window/stats_readout.lua").readout({ lines = false }); return { by = r.tables.t4.crewYearBy, base = r.tables.t4.crewYear, alias = r.check.alias, crewRing = r.check.crewRing, parts = r.tables.t2.ROAD and r.tables.t2.ROAD.rows }'
eval 'local r = require("hummer_age_of_mobility::/features/aom_window/stats_readout.lua").readout(<路線の id>); return { carrier = r.line.carrier, vehicles = r.line.vehicles, n = r.n, crewYear = r.row.crewYear, crew = r.row.crew, by = r.crewYearBy }'
```
- 照らす値（e2e）: `crewYearBy.ROAD = 0.4 × crewYearBy.RAIL`（±1）、`crewYearBy.TRAM = 0.7 × crewYearBy.RAIL`（±1）。路線は `row.crew = vehicles × crewYearBy[carrier] × n ÷ 12`。帳簿の側は、輪の `crew` の ROAD の列 = price_index の請求の `fixed_road + fixed_tram`（`check.alias` が `TRAM = ROAD` のとき。外れていれば ROAD = `fixed_road`、TRAM は別。price_index の `catalogue_price.readout().last_bill`、docs/price_index_ingame.md 2d）。
- 表 2 の crew の行の `perVehicleYear` は倍率 1 の額のまま。乗務員の今の額は `vehicles × perVehicleYear` でなく、`parts` の `Σ vehicles × perVehicleYear` で出す（E3）。
