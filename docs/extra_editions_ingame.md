# 号外と会社の最高記録 — ゲーム内で確認すること

会社で初めての急行・特急・超特急と、初めての 100・200・300 km/h（節目）、会社の最高記録 2 つ（最高速度・最高営業速度）の、しくみ・読む口・e2e の手順です。

| ファイル | 役目 |
|---|---|
| `content/features/aom_window/company.lua` | 記録・節目・走りの判定（ゲームの API を使わない） |
| `content/features/aom_window/company_look.lua` | どの列車をいつ読むか（1 回に最大 20 本） |
| `content/features/aom_window/company_world.lua` | 列車・名前・絵・日付の読み取り（守りつき） |
| `content/features/aom_window/company_readout.lua` | 読む口 |
| `content/features/aom_window/extras.lua`・`extra_text.lua` | 号外のウィンドウの中身と文 |
| `content/features/aom_window/paper_ui.lua`・`paper.css.lua`・`nameplate.tga` | 号外の紙面（絵の場所に入る） |
| `content/features/express_fare.lua` の `newsOf` | その月の、段ごとにいちばん速い鉄道の路線（保存データ `news`） |

## 決まり
- 速さは km/h に直して小数第一位に四捨五入した値を、比べる・保存する・表示する、の全部に使う（83.333 m/s = 300.0）。
- 最高速度: 走っている（EN_ROUTE）プレイヤーの列車の速さ。読んだ時点で上がる。貨物列車とライトレールも数える。
- 100・200・300 は、走りが終わったとき（停車・速さ 0・車庫・売却・60 日）に、その走りの最高で決める。いちばん上の 1 つだけに号外が出て、下は同じ日付で「済み」（`skipped`）になる。
- 急行・特急・超特急は、月の認定で、その月に測った、旅客を運ぶ鉄道の路線のうち、いちばん上の段の 1 つ。最高営業速度は、貨物だけの路線も含めた鉄道の路線の、認定に使う速さの最高。
- まだ決まっていない節目に届いた走りは、保存データの `runs` に残る。
- 読む列車も追っている走りも無い間、保存データを読むのは、ワーカーごとに 30 秒（ゲーム内）に 1 回。
- 記録より最高速度の低い列車は、5 分（ゲーム内の秒で 300 秒）おきにしか読み直さない。買い替えで速くなった列車は、それだけ遅れて対象になることがある。
- 号外は、4 つの出来事（いちご・The Box・PCC・超特急の解禁）のあと、日付の順に 1 つずつ開く。見た印は出来事と同じ `events`（キーは `extra_express` など）。「急行と特急の料金」（`express_fare`）がオフの間は、急行・特急・超特急の号外を出さない。

## 読む口（`company_readout.lua`）
ゲームを変えない。イベントも送らない。ユーザーのテストプレイ中も使える。GUI の Lua で評価する。

```
return require("hummer_age_of_mobility::/features/aom_window/company_readout.lua").readout()
```

| 欄 | 中身 |
|---|---|
| `speed`・`service` | 最高速度・最高営業速度: `kmh`・`y`・`m`・`d`・`line`・`model`（.mdl）・`mu`（既成の編成）・`name` |
| `marks` | 決まった節目（`express`・`limited`・`super`・`speed100`・`speed200`・`speed300`）。欄は記録と同じで、`n` = 決まった順、`skipped` = 飛ばした節目 |
| `runs` | 追っている走り（列車の id ごと）。`since` = 始めの時刻（ゲームの ms） |
| `editions` | 号外が出る節目のキー、出る順 |
| `seen` | 閉じて「見た」になった出来事と号外 |
| `look` | 読み取りの重さ: `trains`（鉄道の車両の数）・`candidates`（候補と追っている走りの本数）・`read`（1 回に読んだ本数）・`limit`（上限）・`lastMs`・`meanMs`・`maxMs`（1 回の時間）・`looks`（数えた回数）・`at`。ゲーム内の約 10 秒ごとに新しくなる |
| `rated` | 最後に取り込んだ認定の月 |
| `why` | 保存データを読めなかった理由 |

ログには、節目が決まるたびに `milestone <キー>: …` が 1 行出る。

## 試験用のイベント
GUI のイベント。`dev_tests` をオン（`dev_tests=2`）で読み込んだゲームだけ。`seen_test` のほかは、見た印も記録も変えない。送り方は `event <イベント> --param '<JSON>'`（`--param` が要る【計測】2026-12-26）。

```
event aom_window.show --param '{"event":"extra_limited","test":true}'
```

| 欄 | 中身 |
|---|---|
| `event` | `extra_express`・`extra_limited`・`extra_super`・`extra_speed100`・`extra_speed200`・`extra_speed300` |
| `sample` | `true` = 節目に届いていても、見本の数字で出す（届いていないゲームでは、いつも見本） |
| `model` | 見本の車両（.mdl の名前）。無ければ、会社の最初の列車。列車が無ければ絵なし |
| `picture` | `false` = 絵の無い並び（D 型） |
| `vehicle`・`line` | 車両名・路線名を、書いた文に替える（長い名前の見え方を撮るため） |

絵の無い紙面に、とても長い車両名と路線名を出す:

```
event aom_window.show --param '{"event":"extra_express","test":true,"picture":false,"vehicle":"London and North Eastern Railway Class A4 4-6-2 Streamlined Pacific No. 4468 Mallard with Double Chimney","line":"Newcastle upon Tyne Central Station - Berwick-upon-Tweed - Edinburgh Waverley Station Express Service"}'
```

閉じるのは `aom_window.hide`（「見た」を付けない）。

プレイヤーが閉じたときと同じに閉じて「見た」を付けるのは `aom_window.seen_test`:

```
event aom_window.seen_test --param '{"event":"extra_speed100"}'
```

`event` は出来事（`strawberries`・`super_express`・`container`・`pcc`）と号外のキー。`welcome`・`era`・`hint` と一緒に送ってもよい。そのウィンドウが開いていれば閉じ、待っている次が開く。ログに `seen_test: event … recorded` が 1 行出る。このゲームでまだ起きていないもの（飛ばした節目、機能がオフのものも）は断り、`… has not come in this game, not marked` が 1 行出る。

「時代と文化圏」タブのボタンと同じ開き方（節目や出来事が起きたものだけ。見た印は変えない）:

```
event aom_window.show --param '{"event":"extra_limited","again":true}'
```

## e2e
### E1 最高速度の値（A6）
1. 直線の長い線路に、記録より速い列車を 1〜3 本走らせる。
2. GUI の eval で、その列車の `MOVE_PATH` の `dyn.speed` を、1 走りの間、できるだけ細かく読む（`steps 1` ずつ進めると、取りこぼさない）。
3. 合格: 読んだ最高（×3.6、小数第一位）と `readout().speed.kmh` の差が 1 km/h 以内。

### E2 重さ（A7）
1. 路線 200 本以上の試験用のセーブ（ユーザーのプレイ用のセーブは使わない）を読み込み、ゲーム内で 5 分以上進める。
2. `event aom_window.look_reset --param '{}'`（`dev_tests=2`。時間と回数を 0 に戻す。記録と節目は変えない）を送り、`readout()` の `look.since` が出たら、さらにゲーム内で 20 分以上進める。測った時間と、その間の速度の倍率を記録に書く。`maxMs` は下がらない値なので、測り直すたびに送る。
3. 合格: `look.candidates` が 20 以上で `look.read` が 20（上限まで読んでいるときの重さを測るため。足りなければ、記録より最高速度の高い列車を走らせる）。そのうえで `look.meanMs` と `look.maxMs` が 5 以下。どちらも保存データへの書き戻しを含む（書き戻しは次の回の数字に入る）。

### E2b 号外の見た目（A5）
1. 列車が 1 本以上あるセーブで、試験用のイベントを 6 種送り、`frame` を撮る（日・英と、文の長い言語 1 つ。字の大きさは小・中・大）。`model` で、横に長い編成の絵と短い絵を 1 つずつ。
2. 6 種とも、`"picture":false` でも撮る。
3. 合格: `final_ja.html`・`final_en.html`・`noimg.html` と並べて、並び・色・字の段が合う。大見出し・日付・会社の歩みの行が切れない。絵が一色の面にならない。紙面の下の端で字が切れない。日付・罫線・写真の右端が 1 本にそろう（本文が短くてスクロールバーが出ないときも）。写真が一面の紙面では速さの数字の右端も同じ線。絵の無い紙面では、ラベル・数字・3 つの枠・車両名と路線名が紙面の左右の中央。ログに ERROR と警告が無い。
4. モックから変えた所（違っていてよい）: 車両名と路線名が 2 行（急行・特急・100・200 では、車両名は写真の下で写真の幅、路線名はその下で紙面の幅いっぱい）、写真がやや低い、超特急・300 の速さは右下に 2 段（上に「営業速度」など、下に数字）、紙の高さがモックの 313 でなく 326（上下の余白込み。特急の字「大」だけ 345）。
5. 名前の寄せ: 写真つきの 100・200 km/h の紙面だけ、車両名と路線名は右寄せで、右端が写真の右端にそろう（長い路線名は左へ伸びる）。急行・特急・超特急・300 km/h は左寄せ。
6. 長い名前: 6 種とも、欄に収まらない車両名・路線名は終わりが「…」になる（字の途中で切れない）。

### E2c 会社の最高記録（A8）
1. `event aom_window.show --param '{"tab":"stats"}'` で統計のタブを開いて撮る（「会社の最高記録」はいちばん上）。
2. 合格: 2 欄に、数字（小数第一位）・車両の絵と名前・路線名・年が出て、`readout()` の `speed`・`service` と合う。数字に乗せるとツールチップが出る。記録の無い新しいゲームでは 2 欄とも「—」。「急行と特急の料金」がオフなら「最高営業速度」の欄が無い。

### E2d 開き直すボタン（A8）
1. 何も起きていない新しいゲームで `event aom_window.show --param '{"tab":"era"}'`。合格: 「出来事」「号外」の見出しが出ない。
2. 節目と出来事のあるセーブで `'{"tab":"era","from":"events"}'`（号外は `"from":"extras"`）を撮る（日・英と、文の長い言語 1 つ。字「大」も）。合格: `tab.html` と並べて合う。ボタンが右の端で切れない。順は、出来事が年の順、号外が日付の順。
3. `readout()` の `seen` を読み、`"again":true` で号外と出来事を 1 つずつ開いて撮り、`aom_window.hide` で閉じる。合格: 最初に開いたときの絵と同じ中身で、`seen` が前と同じ。

### E3 走らせて出す（A10）
場面は `probe-scene-extra-run-1`（1910-01-01 から。急行だけに届く旅客の路線 ER-Express と、バニラの Atlantic 4-4-2〔最高速度がちょうど 100.0 km/h【ソース 40464】〕の単機の路線 ER-Atlantic。客席の無い ER-Atlantic は、急行・特急の号外の対象外）。`dev_tests=2` で読み込む。

1. 時間を進める前に `event aom_window.seen_test --param '{"welcome":true,"era":true,"hint":"rail"}'` を送り、ログの `seen_test: … recorded` を見る。そのあと `frame` で見て、時代紹介が開いたままなら `'{"era":true}'` をもう 1 回送る。ようこそのページを `aom_window.hide` で閉じると、読み直すまで、時代紹介・出来事・号外が開かない。
2. 進める。ウィンドウは 1 つずつ開き、閉じるまで次は待つ。出来事（1910 年 3 月ごろの「いちご」）が開いたら `event aom_window.seen_test --param '{"event":"strawberries"}'` で閉じる。
3. Atlantic が 100.0 を出して次の駅に停まると 100 km/h の号外、7 月のはじめの認定で急行の号外が開く。それぞれ、絵を撮ってから `'{"event":"extra_speed100"}'`・`'{"event":"extra_express"}'` を `seen_test` で送って閉じる。合格: ログの `milestone speed100` と `milestone express` が 1 行ずつ。`aom_window.show` を送らずに、号外が 1 回ずつ開く。`readout()` の `seen` に 2 つのキーが入る。
4. 2 つの列車を売り、路線を消し、別名で保存して読み直す。合格: `readout()` の `speed`・`service`・`marks`・`seen` が前と同じで、号外は開き直さず、`"again":true` で開いた中身が 3 の絵と同じ。
