# 町の成長と経済のタブの値（AoM ウィンドウ）— ゲーム内で確かめること

AoM ウィンドウの「町の成長」タブの一番上の 2 つのセクション（産業の解禁・町の表）と、「経済」タブの物価と人件費のグラフの、値の元・読み方・読む口です（D-20261225-04）。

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

## 読む口（`values_readout.lua`）
ゲームを変えない。イベントも送らない。GUI の Lua で評価する。

```
return require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout()
return require("hummer_age_of_mobility::/features/aom_window/values_readout.lua").readout({ source = false })
```

| 欄 | 中身 |
|---|---|
| `shown.index` | グラフ: `year`・`legend`（`{ key, name, value }`）・`xMin`・`xMax`・`yMax`・`xTicks`・`yTicks`・`xLabels`・`yLabels`・`series`（`{ key, xs, ys }`、先のものが上に描かれる） |
| `shown.unlock` | 産業の解禁: `height`・`soon`・`label`・`chips`・`cols`（左から。`{ id, name, tip, level, need, now, miss, above, step, note, short }`）・`legend` |
| `shown.towns` | 町の表: `columns`・`rows`（`{ id, town, level, low = { key, step, pct, tip }, speed, cargo, exp }`、全部の町）・`limit`・`more`。`low.tip` は、乗せたときの文（改行 `\n` でつないだもの。1 行目 = 名前と %、2 行目 = 「下げるもの（バニラ）」、3 行目 = 原因。騒音と公害は 1 行目だけ） |
| `shownAt` | そのスナップショットの時刻（`core/clock.lua`） |
| `source` | 今のゲームの値: `towns`（評価・レベル）・`unlock`・`speed`・`prosperity`・`inflation`（`{ source = false }` で省く） |
| `why` | `source` を読めなかった理由 |

- `shown` は、ウィンドウに最後に渡したスナップショットの値（ウィンドウを開いている間、約 2 秒ごと。どのタブでも）。一度も開いていなければ nil。セクションが出ていないときは、その欄が nil。
- `shown` は渡した値で、描けたかどうかは入らない（グラフと評価の棒が使えないときは、ログの行で分かる）。
