# 町の成長・経済・期待速度と速達性のタブの値（AoM ウィンドウ）— ゲーム内で確かめること

AoM ウィンドウの「町の成長」タブの一番上の 2 つのセクション（産業の解禁・町の表）と、「経済」タブの物価と人件費のグラフ（D-20261225-04）、「期待速度と速達性」タブの一番上の、旅客がかけた時間の表（D-20261227-01）の、値の元・読み方・読む口です。

| ファイル | 役目 |
|---|---|
| `content/features/aom_window/values_view.lua` | 値からデータを作る（ゲームの API を使わない） |
| `content/features/aom_window/text_width.lua` | 字の幅（町の名前を折る所を決める） |
| `content/features/aom_window/values_ui.lua` | データから部品を作る |
| `content/features/aom_window/values_readout.lua` | 読む口 |
| `window.script.lua` の `indexChart`・`ratingBar` | ゲームのグラフ（`builtin.Chart`）と評価の棒（`town_react_util.RatingBar`）を使う所 |

## 物価と人件費のグラフ（経済のタブ）
- 出るのは、price_index がオンで、バニラの設定「インフレ」が「なし」以外で、年が 1900 以降に読めるとき。ほかは「今のゲームでの値」の見出しと、インフレの設定の行だけになる（price_index がオフなら、それも出ない）。
- 値: `core/price_index.lua` の `priceAt`・`wageAt`（請求に使うものと同じ）。縦軸は対数で、`yMax`・`ys` は倍率の log10。目盛りは 1・2・5 の段で、9 つ以上になるときは 10 の累乗だけに字が付く。
- 横軸は 1900〜2050 年。2050 年を過ぎたら、50 年ずつ伸びる。今年までが濃い線、先が薄い線、白い縦線が今年。
- 線の色は人件費が黄、物価が青。
- グラフはマウスを通す（`mouseTransparent`）。ホイールはページのスクロールになり、グラフのツールチップは出ない。
- グラフの部品が使えないときは、ログに `graph of prices and wages not drawn: no chart` が 1 回出て、設定の行だけになる。

## 産業の解禁（町の成長のタブ）
- 値: 保存データ `industry_unlock` の `next`（`h`・`ids`・`soon`）と、町の一覧のレベル。順位と要るレベルは `industry_unlock/rules.lua` の `rows`。
- 絵の高さは、次の解禁の高さ（`next.h`）。解禁する品目の無い高さは飛ばすので、「今の高さ + 1」とは限らない。`next` の無い最初の月は高さ 5 で、候補の行が出ない。
- 並び: 1 番目の町が真ん中、2 番目がその左、3 番目がその右。
- 段: 青 = 今のレベル（要るレベルまで）、黄の枠 = 足りない、濃い青に枠 = 必要より上（何段上でも 1 段）。
- 町の名前: 列の幅（123）に入らない名前は 2 行に折る（`values_view.lua` の `breakName`）。字の幅は、ゲームのフォントの送り幅から数える（`text_width.lua`）。字の大きさの設定ごとに決まり、読めないときは「大」として折る。2 行にも入らない名前は、終わりを「…」にする。ツールチップは、折らない元の名前。
- 来月解禁（`soon`）のときは、全部の町が「達成」。
- 出ないとき: 機能がオフ、`allDone`、月の見回りのあと（`month` がある）に `next` が無い。

## 町の表（町の成長のタブ）
- 並び: いちばん低い評価の低い順 → 町の名前。評価の読めない町は最後。10 町を超えたら、残りは「ほか N 町」のボタンで開く。
- いちばん低い評価: 6 つの評価の最小。棒はバニラと同じ 6 分の 1 刻み（0〜5）。棒かアイコンに乗せると、名前と %、下げるもの、原因の 3 行が出る（例: 「交通 34%」「下げるもの（バニラ）」「町の道路の渋滞」）。騒音と公害は、名前と % の 1 行だけ（「騒音 49%」。下げるものが町の騒音・町の公害で、原因の説明にならないため）。
- 旅客の速さ: `passenger_speed_xp` の保存値の、市外の移動の平均（期待速度比）。
- 安定して届く貨物: `prosperity_xp` の保存値の `have` / `need`。
- 町の経験値: 速達性と豊かさの上乗せの合計（足し算。`prosperity_xp/model.lua` の `combine`）。
- どの町にも値の無い列は出ない。1 つの町に無い値は「—」。

## 旅客がかけた時間（期待速度と速達性のタブ）
- 値: `passenger_speed_xp` の保存値 `hist["<町の id>"]`（直近 12 か月、古い月が先）。
  - `o` = 期待速度比。月ごとの `{ 件数, 期待速度比の和 }`。
  - `ot` = 時間。1 町に文字列 1 つで、月ごとに `件数,歩く,待つ,乗る,乗り換え,欠けた旅の件数,比の計算に渡した時間;`（秒の整数。月が閉まるときに丸める。4 つの和は、丸めた合計に合う）。月の数は `o` と同じ。時間の無い月（標本が無い、または古いセーブの分）は `;` だけで、平均に入らない。
  - 文字列にしているのは、状態が AoM 全体で 1 つの表で、標本のたびに全部が写されるため（要素の数を増やさない）。壊れた文字列は、時間が無いものとして扱い、次に月が閉まるときに作り直す（期待速度比と倍率はそのまま）。
- 1 件の旅の分け方は `passenger_speed_xp/model.lua` の `parts`: 歩く = 最初の乗車の前と、最後の乗車が終わってから着くまで。待つ = 最初の乗車の前の駅。乗る = 乗車（車の記録も）。乗り換え = 最初の乗車の終わりから最後の乗車の始まりまでの、乗車以外の時間 + 1 回 5 分。乗車の記録が無い旅は、全部「歩く」。
- 出発の記録が残っていない旅（欠けた旅）は、残っている分だけを入れる。いちばん古い記録そのものの長さは分からないので 0。欠けた旅が 4 分の 1 以上の町は、合計に「以上」が付く。
- 続く 2 つの乗車の記録が、間に何もはさまず、同じ車両なら、1 回の乗車と数える（期待速度比と、月のログの `changes` にも効く）。
- 並び: 期待速度比の低い順 → 町の名前。値の無い町は最後で「—」。10 町を超えたら、残りは「ほか N 町」のボタンで開く。
- 棒: 全部の町（折りたたみの中も）の合計のいちばん長いものが 184、2 刻み。値のある項目は最小 2。色は `chart_colors.gres` の 1〜4 番。
- 表示で 0.0 分になる項目は「—」で、棒にも出ない（合計には入っている）。
- 出ないとき: 機能がオフ、時間の値を持つ町が 1 つも無い（新しいゲームの最初の月が閉まるまで）。

### 確認の手順（e2e）
1. 試験用のセーブを `dev_tests = 2`・`passenger_speed_xp__method = 2`（全数）で読み込み、13 か月以上進める。値は月が閉まるときにだけ変わる。
2. 毎月、下の「町ごとの平均を直接読む」で値を読み、住民の LOG_BOOK から別に計算した内訳と比べる。
3. `total` と `charged`（期待速度比の計算に渡した「所要秒 + 300 × 乗り換えの回数」の平均。同じ旅の集まり）が、1 件あたり 1 秒以内で一致する（月ごとに秒の整数へ丸めるため、ずれは 1 か月の和で 1 秒まで）。`total` は 4 つの和、`charged` は比の側の式から、別々に足している。
4. 表の絵: `event aom_window.show --param '{"tab":"speed","from":"trips"}'`。折りたたみも開くなら `"open":"trips"` を足す。

### 重さの比べ方（変更の前と後）
同じセーブを、変更の前の版と後の版で、同じ計算方式・同じ速度・同じ月数だけ進めて比べる。AoM の「処理時間の計測」をオンにする（`--param hummer_age_of_mobility:perf_meter=2`。「細かい計測」はオフのまま）。値は、終わった月の分がセーブの state の `core.perf.months` に入る（直近 3 か月。遅れて増えることがある。`docs/perf_meter_ingame.md`）。

```
local e = api.engine.system.gameScriptSystem.getEntityForGameScript("hummer_age_of_mobility::/age_of_mobility.gs"); local c = api.engine.getComponent(e, api.type.ComponentType.GAME_SCRIPT); local st = c.state; if type(st) ~= "table" then st = c.state_native:asTable() end; local o = {}; for month, m in pairs(st.core.perf.months) do local r = { w = m.w }; for _, id in ipairs({ "_all", "passenger_speed_xp" }) do local f = m.b[id] or {}; r[id] = { arrive = f["event:OnToArriveAtDestination"], update = f.update } end; o[month] = r end; return o
```

- 1 つの値は `{ n = 回数, us = 合計 µs, max = 最大 µs }`。平均 = `us / n`。
- **到着イベントの側**は `_all.arrive`: イベント 1 回の全体で、state の読み出しと、標本のたびの書き戻しを含む（`passenger_speed_xp.arrive` は書き戻しを含まない）。ほかの機能が同じイベントでする仕事と、標本の無い到着も入るので、同じ条件の前後の差で見る。`us / n` と `max` を比べ、`n` も近いことを確認する。
- **月の処理**は `update` の `max`（月が閉まる 1 回がいちばん重い）。`passenger_speed_xp.update` は計算だけ、`_all.update` は書き戻しも含む。
- 履歴が 12 か月たまるまで state は大きくなるので、比べるのは 13 か月以上進めたあとの月。

## 読む口（`values_readout.lua`）
ゲームを変えない。イベントも送らない。GUI の Lua で評価する。

```
return require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout()
return require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout({ source = false })
```

旅客がかけた時間の、町ごとの平均を直接読む（ウィンドウを開いていなくてよい。秒）:

```
local o = {}; local m = require("hummer_age_of_mobility::/features/passenger_speed_xp/model.lua"); for id, h in pairs(require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout().source.speed) do o[id] = m.timeMean(h.ot) end; return o
```

| 欄 | 中身 |
|---|---|
| `shown.index` | グラフ: `year`・`legend`（`{ key, name, value }`）・`xMin`・`xMax`・`yMax`・`xTicks`・`yTicks`・`xLabels`・`yLabels`・`series`（`{ key, xs, ys }`、先のものが上に描かれる） |
| `shown.unlock` | 産業の解禁: `height`・`soon`・`label`・`chips`・`cols`（左から。`{ id, name, tip, level, need, now, miss, above, step, note, short }`）・`legend` |
| `shown.towns` | 町の表: `columns`・`rows`（`{ id, town, level, low = { key, step, pct, tip }, speed, cargo, exp }`、全部の町）・`limit`・`more`。`low.tip` は、乗せたときの文（改行 `\n` でつないだもの。1 行目 = 名前と %、2 行目 = 「下げるもの（バニラ）」、3 行目 = 原因。騒音と公害は 1 行目だけ） |
| `shown.trips` | 旅客がかけた時間: `columns`・`rows`（`{ id, town, ratio, total, walk, wait, ride, change, bar = { { key, w } }, secs }`、全部の町。文は分、`secs` は秒の `{ n, walk, wait, ride, change, total, charged, lower }`、`lower` は欠けた旅の割合）・`limit`・`more` |
| `shownAt` | そのスナップショットの時刻（`core/clock.lua`） |
| `source` | 今のゲームの値: `towns`（評価・レベル）・`unlock`・`speed`・`prosperity`・`inflation`（`{ source = false }` で省く） |
| `why` | `source` を読めなかった理由 |

- `shown` は、ウィンドウに最後に渡したスナップショットの値（ウィンドウを開いている間、約 2 秒ごと。どのタブでも）。一度も開いていなければ nil。セクションが出ていないときは、その欄が nil。
- `shown` は渡した値で、描けたかどうかは入らない（グラフと評価の棒が使えないときは、ログの行で分かる）。
