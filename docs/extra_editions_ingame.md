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
- 最高速度の駅間（`from` → `to`）: 記録が上がったときだけ、その列車の路線の停車を読む。`to` = 向かっている停車（`stopIndex`）、`from` = その 1 つ前（先頭なら最後）。前の停車の発車（`lineStopDepartures`）が全停車でいちばん新しいときだけ付ける。車庫から出たばかり・停車を飛ばした・路線なしのときは付けない。駅名はそのときの文字で残し、あとで駅名を変えても、駅を消しても変わらない。最高営業速度・節目・走りには付かない。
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
| `speed`・`service` | 最高速度・最高営業速度: `kmh`・`y`・`m`・`d`・`line`・`model`（.mdl）・`mu`（既成の編成）・`name`。`speed` には、駅間が分かるとき `from`・`to`（駅名の文字）も付く |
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

「統計」タブの最高速度に、見本の路線名と駅間を出す（長い名前の見え方を撮るため。記録も保存データも変えない。`from`・`to` を省くと駅間なし。記録の無いゲームでは見本の数字）:

```
event aom_window.show --param '{"tab":"stats","record":{"line":"東西本線","from":"新大阪","to":"岡山"}}'
```

見本は、タブを替える・閉じる・`record` の無い `aom_window.show` を送ると消える。ログの `test view: tab stats …` の行の終わりに `record's names given` が付く。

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
2. 合格: 2 欄に、数字（小数第一位）・車両の絵と名前・路線名・年が出て、`readout()` の `speed`・`service` と合う。数字に乗せるとツールチップが出る。記録の無い新しいゲームでは 2 欄とも「—」。「急行と特急の料金」がオフなら「最高営業速度」の欄が無い。`speed` に `from`・`to` があれば、最高速度の路線名のうしろに「（前の駅 → 次の駅）」が付き、無ければ路線名だけ。最高営業速度には付かない。
3. 駅間の長さを替えて撮る（日・英と、文の長い言語 1 つ。字の大きさは小・大）。短い名前は上の「東西本線」の例。長い名前と、とても長い名前:

```
event aom_window.show --param '{"tab":"stats","record":{"line":"Newcastle upon Tyne - Edinburgh Waverley Express","from":"Newcastle upon Tyne Central Station","to":"Edinburgh Waverley Station"}}'
event aom_window.show --param '{"tab":"stats","record":{"line":"London King'"'"'s Cross - Peterborough - Doncaster - York - Newcastle upon Tyne - Edinburgh Waverley Express Service","from":"Newcastle upon Tyne Central Station North Eastern Railway Main Line Platforms","to":"Edinburgh Waverley Station North British Railway Main Line Platforms"}}'
```

4. 合格（行の数では決めない。字の大きさと言語で折り返しの数が変わるため）:
   - 短い名前: 路線名のうしろに「（前の駅 → 次の駅）」が続く。
   - 長い名前・とても長い名前: 路線名の下に、駅間「前の駅 → 次の駅」が別の行で始まる（括弧なし）。どちらの行も、欄の幅を超えたら折り返してよい。
   - どの絵でも、路線名と両方の駅名が終わりまで全部読める（途中で切れない、「…」にならない、右の欄にかからない）。
   - 撮ったあと `readout()` の `speed` が前と同じ。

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

### E4 最高速度の駅間（値と重さ）
確認するのは、`readout().speed` の `from`・`to` が、列車が実際に走っていた駅間と合うこと（A6）と、駅間の読みの重さ（A7）。E4-1〜E4-4 はどれもセーブを読み直して始める（記録は上がるだけで、下げられないため）。

#### E4 の場面
`probe-scene-record-section-1`（2026-12-29 に作成。id は試験用のセーブの台帳にある）。作るときの条件:
- 1981 年、平らな土台、町・産業なし、所持金 10 億、`dev_tests=2`、AoM はこの機能の入った版。ようこそ・時代紹介・ヒント rail は「見た」。
- まっすぐな単線（`simple` = 制限 100 km/h）が 1 本。x の小さいほうから順に、車庫 D1・駅 A・駅 B・駅 C・駅 X・車庫 D2。駅は 4 つとも同じ型・同じ向きの通り抜けの駅で、ホームは 320 m（`probe-scene-extra-load-3` の駅と同じ。10 両は約 225 m）。
- 駅の `build` の点どうしの間隔（同じ型・同じ向きなので、ホームの中心どうしの間隔と同じ）: A–B 700 m・B–C 1,000 m・C–X 3,500 m。例: x = -3000・-2300・-1300・2200。ホームの端は `build` の点から +140 m と -180 m なので、駅と駅の間の線路は 380 m・680 m・3,180 m になる。
- 車庫は駅の外側で、ホームの端から 250 m 離して本線の延長に置く: D1 は A の点から -430 m（load-3 と同じ置き方）、D2 は向きを逆にして X の点から +390 m。D1 は A とだけ、D2 は X とだけつなぐ。
- 駅の駅名（station group の名前）は「A」「B」「C」「X」。
- 路線 L1 = A・B・C、路線 L2 = C・X・B（どちらも停車 3 つ、この順）。L2 に列車は入れない。
- 列車は 1 本（HST 125 の 10 両 = 先頭車 4472 ×1 ＋ 中間車 4473 ×9。先頭車は 1 両だけ。2 両だと C→A で 100 km/h に届き、上がる余りが無くなる）。D1 で買って L1 に入れ、時間を進めずに保存（記録なし・発車の前）。
- 車庫と駅は `build` の `--name` を付けずに建て（`probe-build N` になる）、駅名は `rename` で付ける。読み直したあとの `build --remove` は、この名前で、params に probe の印（`build` が付ける）もある物だけを消せるため【ソース】。駅・車庫の construction の id、路線・列車の id を、台帳の行に書く。
- 出る速さの見込み【計算】: D1→A 57、A→B 69、B→C 78、C→A 94、C–X を通る走りは制限の 100（記録は 100.5）km/h。1 周目の区間ごとに記録が上がり、2 周したあとも、C–X の側を通る走りでだけ、まだ上がる。計算は、10 両 394 t、加速度 = min(160 kN, 1,691 kW ÷ 速さ) ÷ 重さ − 0.0215 m/s²、減速 2.5 m/s²、走る距離 = 点どうしの間隔。同じ編成の計測（間隔 2,000 m で 98.6、車庫から 430 m で 56.5）に対して、計算は 98.9 と 57.1。
- 作ったら 2 周走らせて、記録が 97 km/h 以下で止まることを見る（保存するのは走らせる前）。超えるなら A–B と B–C の間隔を詰める。

#### 準備（E4-1〜E4-4 で共通）
空のフォルダで、次の 2 つのファイルを作る。

`e4.lua`（読むだけ。時刻・記録・全部の列車の状態と位置・路線の停車の位置）:

```lua
local C, S = api.type.ComponentType, api.type.enum.TransportVehicleState
local get = api.engine.getComponent
local function mid(id)
	local ok, x = pcall(function()
		-- a train may have its box on its carriages only (as the base's mission_task_util.tl looks for it)
		local bv = get(id, C.BOUNDING_VOLUME) or get(get(id, C.CARRIAGE_LIST).carriages[1], C.BOUNDING_VOLUME)
		local b = bv.bbox
		return math.floor((b.min.x + b.max.x) / 2 + 0.5)
	end)
	return ok and x or "none"
end
local out = { t = get(api.engine.util.getWorld(), C.GAME_TIME).gameTime, trains = {} }
out.speed = require("hummer_age_of_mobility::/features/aom_window/company_readout.lua").readout().speed or {}
for _, id in ipairs(api.engine.util.vehicle.getVehiclesByCarrier(api.type.enum.Carrier.RAIL)) do
	local tv = get(id, C.TRANSPORT_VEHICLE)
	local r = { id = id, line = tv.line, stopIndex = tv.stopIndex, dep = {}, stops = {}, x = mid(id), state = "?",
		v = math.floor(api.engine.util.vehicle.getSpeed(id) * 36 + 0.5) / 10 }
	for _, k in ipairs({ "IN_DEPOT", "EN_ROUTE", "AT_TERMINAL", "GOING_TO_DEPOT" }) do if tv.state == S[k] then r.state = k end end
	for i = 1, #tv.lineStopDepartures do r.dep[i] = tv.lineStopDepartures[i] end
	local line = tv.line >= 0 and get(tv.line, C.LINE) or nil
	for i = 1, line and #line.stops or 0 do
		local g = line.stops[i].stationGroup
		r.stops[i] = { name = api.engine.util.getEntityName(g), x = mid(get(g, C.STATION_GROUP).stations[line.stops[i].station + 1]) }
	end
	out.trains[#out.trains + 1] = r
end
return out
```

`e4.sh`（`<ツール>` = ゲームを動かすコマンドラインのツールのパス、`<担当>` = 自分の名前に替えて `source e4.sh`。ツールと、E4-5 の場面のフォルダの場所は、このリポジトリの外の手引きにある）:

```sh
T="python3 <ツール> --owner <担当>"
# walk <答え.jsonl> <回数>: 2 秒（10 歩）ずつ進めて 1 行ずつ読み足す
walk() { local i; for i in $(seq 1 "$2"); do $T steps 10 > steps.json || { cat steps.json; return 1; }; now "$1" || return 1; done; }
# now <答え.jsonl>: 進めずに 1 行読み足し、最後の行を出す
now() { $T eval --file e4.lua > eval.json || { cat eval.json; return 1; }; python3 - "$1" <<'P'
import json,sys
s=open('eval.json').read(); d=json.JSONDecoder().raw_decode(s[s.find('{'):])[0]
if not d.get('ok'): sys.exit('NG '+s[:600])
v=d['value']; open(sys.argv[1],'a').write(json.dumps(v,ensure_ascii=False)+'\n'); L=lambda x:list(x.values()) if isinstance(x,dict) else x
p=v['speed'] if isinstance(v['speed'],dict) else {}
for r in L(v['trains']): print(v['t'],r['state'],'x',r['x'],'v',r['v'],'line',r['line'],'stopIndex',r['stopIndex'],'dep',L(r['dep']),'| 記録',p.get('kmh'),p.get('from'),'→',p.get('to'))
P
}
```

ゲームは `$T launch --load probe-scene-record-section-1 --purpose e2e:E4` で起動し、`$T pause` で止めておく（`steps` は止まっている間だけ動く）。2 回目からは `$T load probe-scene-record-section-1` と `$T pause`。V = 列車、L1・L2 = 路線、D1 = 車庫 D1 の construction の id を、台帳の行と `now start.jsonl` の出力で確認する。始めに、`start.jsonl` の記録が None でないなら場面が違い、停車（`stops`）の `x` に `none` があるなら駅の位置が読めていないので、止めて書く。列車の `x` は、車庫の中では読めないことがあるので、ここでは見ない。発車したあとの行（`v` が 0 より大きい行）でも `none` のままなら、止めて書く。

#### E4-1 駅間と向き
1. 読み込んで `now e1.jsonl`、続けて `walk e1.jsonl 400`。列車が A・B・C の全部に停まって 2 周するまで続ける（足りなければ `walk` を足す）。
2. 判定（`stopIndex` を使わず、列車が停まっていた駅を位置から決める。記録が上がった読みごとに、その前後に停まった駅と `from`・`to` を比べる）:

```sh
python3 - e1.jsonl <<'P'
import json,sys
L=lambda x:list(x.values()) if isinstance(x,dict) else x
rows=[json.loads(l) for l in open(sys.argv[1])]; at=[]
for v in rows:
    r=L(v['trains'])[0]
    at.append(min(L(r['stops']),key=lambda s:abs(s['x']-r['x']))['name'] if r['state']=='AT_TERMINAL' else None)
last=None; ng=0; legs=set(); early=0
for i,v in enumerate(rows):
    p=v['speed'] if isinstance(v['speed'],dict) else {}
    if p.get('kmh')==last: continue
    last=p.get('kmh')
    if at[i]: print(v['t'],last,'停車中の読み（この行は比べない）',p.get('from'),p.get('to')); continue
    a=next((x for x in reversed(at[:i]) if x),None); b=next((x for x in at[i:] if x),None)
    if b is None: print(v['t'],last,'次の停車の前に読みが終わった（この行は比べない）'); continue
    want=(a,b) if a else (None,None); got=(p.get('from'),p.get('to')); ok=want==got; ng+=not ok
    if a and ok: legs.add(want)
    if not a: early+=1
    print(v['t'],last,'実際',want,'記録',got,'OK' if ok else 'NG')
print('NG',ng,'/ 合った駅間',sorted(legs),'/ 最初の停車より前の記録',early)
print('不合格' if ng else '合格' if ('C','A') in legs and len(legs)>1 and early else '決められない（場面が足りない）')
P
```

3. 合格: 終わりの行が「合格」。中身は、`NG 0` で、合った駅間に、`('C', 'A')`（最後の停車から先頭へ戻る区間）と、ほかの 1 つ以上がある。最初の停車より前の記録が 1 以上（その行は `実際 (None, None) 記録 (None, None) OK` = 車庫を出たばかりは駅間なし）。「決められない」は不合格ではない。2 周していなければ `walk` を足し、していれば場面の間隔を直す。

#### E4-2 車庫からの出直し
直前に走っていた駅間の外にある車庫（D2 = 駅 X の先）へ入れて出直させる。車庫が駅間の中や出発した駅のそばにあると、正しくない駅間が付いても、たまたま合って見える。
1. 読み直して `walk e2.jsonl 400`（2 周）。そのあと `walk e2.jsonl 1` を、A を出て B に着く前（`EN_ROUTE`、`stopIndex 1`、x が A と B の間）の行が出るまで繰り返す。最後の行の記録を R1 と書く（見込みは 94 前後。97 を超えていたら、C–X を通っても上がる余りが小さいので、場面の間隔を直す）。
2. 近い車庫 D1 を消し（命令は、行けるいちばん近い車庫へ送るため）、車庫へ送る:

```sh
$T build --remove <D1>
$T eval --write 'api.cmd.sendCommand(api.cmd.makeVehicleSendToDepotCmd(<V>, false)) return 1'
walk e2.jsonl 150
```

   `GOING_TO_DEPOT` になり、x が X を越え、`IN_DEPOT` になるまで `walk` を足す。`GOING_TO_DEPOT` にならない・別の車庫に入ったときは、ここで止めて、その行を書く。
3. 出直させる。向かう停車は、車庫へ送る前と同じ番号 1（= B。前の駅間 A → B が誤って付きやすい、いちばん厳しい場合）:

```sh
$T eval --write 'api.cmd.sendCommand(api.cmd.makeVehicleSetLineCmd(<V>, <L1>, 1)) return 1'
$T steps 1
now e2b.jsonl
walk e2b.jsonl 200
```

   `now` の行（出直しの直後の `stopIndex` と `dep` = `lineStopDepartures`）を記録に書く。命令が通ったかは `state` で決める: `walk` の始めの 5 行までに `EN_ROUTE` になれば通った。5 行目でも `IN_DEPOT` のままなら断られたとみて、番号 2（= C）で送り直し、そのことも書く。それでも `IN_DEPOT` のままなら止める。（`line` は車庫の中でも前の値が残っていることがあるので、決め手にしない。）`walk` は、出直してから最初の停車に停まり（`AT_TERMINAL`）、そこを発車する（`EN_ROUTE`）まで続ける。
4. 合格: `e2b.jsonl` の、出直しから最初の停車を発車するまでの行で、記録が R1 より上がり、上がった記録（R1 より大きい `kmh`）の `from`・`to` がどれも None。判定:

```sh
python3 - e2b.jsonl <R1> <<'P'
import json,sys
L=lambda x:list(x.values()) if isinstance(x,dict) else x
up=ng=stood=0; left=False
for l in open(sys.argv[1]):
    v=json.loads(l); r=L(v['trains'])[0]; p=v['speed'] if isinstance(v['speed'],dict) else {}
    if r['state']=='AT_TERMINAL': stood=1
    elif stood and r['state']=='EN_ROUTE': left=True; break
    if (p.get('kmh') or 0)>float(sys.argv[2]):
        up+=1
        if p.get('from') or p.get('to'): ng+=1; print('NG',v['t'],p.get('kmh'),p.get('from'),p.get('to'),r['stopIndex'],L(r['dep']))
print('不合格' if ng else '合格' if up and left else '決められない（記録が上がっていない）' if not up else '決められない（最初の停車の発車まで読んでいない）')
P
```

   不合格なら、条件（`company_world.lua` の `endsOf`）を直すので、NG の行と 3 の `now` の行を添えて aom-design へ。

#### E4-3 走行中に別の路線へ付け替え
1. 読み直して `now e3.jsonl`。そのあと `walk e3.jsonl 1` を、**1 周目に A を出た直後**（`EN_ROUTE`、`stopIndex 1`、x が A と B の間、v が 50 より下）の行が出るまで繰り返し、そこで止める。最後の行の記録を R1 と書く（56.3 前後で、駅間なし）。2 周してからでは、最初の停車までに R1（94 前後）を超えられず、決められない【計測】2026-12-29。
2. L2 へ付け替える。向かう停車は番号 1（= X。その 1 つ前は L2 の C で、列車が実際に出た A と違う）。最初の停車が番号 1 にならなくてもよい（A と B の間からは 2 = B になった【計測】2026-12-29）:

```sh
$T eval --write 'api.cmd.sendCommand(api.cmd.makeVehicleSetLineCmd(<V>, <L2>, 1)) return 1'
$T steps 1
now e3b.jsonl
walk e3b.jsonl 200
```

   `now` の行（付け替えの直後の `line`・`stopIndex`・`dep`）を記録に書く。命令が通ったかは `line` で決める: L2 の id なら通った。前の値のままなら `$T steps 5` と `now e3b.jsonl` をもう 1 回だけ送り、それでも L2 でなければ、断られたと書いて止める。`walk` は、新しい路線の最初の停車に停まり、そこを発車するまで続ける。
3. 合格: 新しい路線の最初の停車を発車するまでの、R1 より大きい記録（B までに 68 前後へ上がる見込み）の `from`・`to` がどれも None。判定は E4-2 の 4 のコマンドで、`e2b.jsonl` を `e3b.jsonl` に、R1 をこの回の値に替える。不合格のときの扱いも同じ。

#### E4-4 消して、保存して、読み直す
1. 読み直して `walk e4.jsonl 400`（2 周）。最後の行の記録に `from`・`to` があることを見る。2 月のはじめに出来事「いちご」のウィンドウが開く【計測】ので、絵を撮る前に `$T event aom_window.seen_test --param '{"event":"strawberries"}'` で閉じる。`$T event aom_window.show --param '{"tab":"stats"}'` のあと `$T frame --out before.png`。
2. `$T sell --vehicle <V> --via gui`、`$T line delete <L1>`、`$T line delete <L2>`。消す 2 つの駅の construction の名前を `$T rename --entity <construction> "probe-build A"`（もう 1 つも同じ形で。例 `"probe-build C"`）に戻してから、`$T build --remove <from の駅>,<to の駅>`（construction の id）。名前を戻すのは、読み直したあとの `build --remove` が、名前が `probe-build` で始まり、params に probe の印（`build` が付ける）もある物だけを消すため【ソース】。`$T stations` に 2 つの駅が無いことを見る。断られた物があれば、答えの文を書いて止める（「消しても残る」の確認になっていないため）。
3. `$T steps 100`。「いちご」のウィンドウが開いていれば、保存の前に 1 と同じに閉じる。`$T save probe-record-section-after`、`$T load probe-record-section-after`、`$T pause`。

```sh
$T eval --file e4.lua
$T event aom_window.show --param '{"tab":"stats"}'
$T frame --out after.png
```

4. 合格: `speed` の全部の欄が、1 の最後の行と同じ。`after.png` の最高速度の欄が `before.png` と同じ（路線名・両方の駅名・数字・年）。

#### E4-5 重さ（A7）
場面は `probe-scene-extra-load-3`（列車 24 本、停車 2 つの路線、発車の前に保存）。前の計測では、記録は最初の停車のころ 66.7 km/h で、そのあとの区間で 100.5 まで上がった【計測、scenes/extra/load3/e2/r03〜r08.json】ので、発車の前から測れば、駅間の読みが通る。100.5 に届いたあとは記録が上がらず、駅間は読まれないので、途中から測り直した数字は使わない。

1. `look_reset` を発車の前に送ってから通して測る。これをまとめてするのが場面のスクリプト `e2.sh`（読み込む → 止める → `look_reset` → 始めの状態の確認 → 約 28 分）。要る 4 つのファイルだけを写し（フォルダ全体は約 500 MB ある）、担当の名前を替えて回す:

```sh
mkdir -p scenes/extra
cp <場面のフォルダ>/env.sh scenes/
cp <場面のフォルダ>/extra/{e2.sh,readout.lua,count.lua} scenes/extra/
sed -i 's/--owner aom-scene/--owner <担当>/' scenes/env.sh
source scenes/env.sh
$T launch --load probe-scene-extra-load-3 --param hummer_age_of_mobility:dev_tests=2 --purpose e2e:E4-5
bash scenes/extra/e2.sh probe-scene-extra-load-3 "$PWD/w" | tee w.log
```

2. 判定（`r*.json` は各段の `readout()`）:

```sh
python3 - w <<'P'
import glob,json,sys
prev=None; reads=[]; low=[]
for f in sorted(glob.glob(sys.argv[1]+'/r[0-9]*.json')):
    s=open(f).read(); v=json.JSONDecoder().raw_decode(s[s.find('{'):])[0]['value']; p=v.get('speed') or {}; k=v.get('look') or {}
    p=p if isinstance(p,dict) else {}
    if p.get('kmh')!=prev and p.get('from') and p.get('to'): reads.append(p['kmh'])
    if f[-8:]!='r00.json' and (k.get('candidates',0)<20 or k.get('read')!=20): low.append(f)
    if p.get('kmh')!=prev: print(f[-8:],p.get('kmh'),p.get('from'),'→',p.get('to'),'max',k.get('maxMs'))
    prev=p.get('kmh')
print('終わり',p.get('kmh'),p.get('from'),'→',p.get('to'),'平均',k.get('meanMs'),'最大',k.get('maxMs'),'/ 駅間つきで上がった記録',reads,'/ 本数の足りない段',low)
print('決められない（測れていない）' if low or len(reads)<2 or not (p.get('from') and p.get('to')) else '不合格' if k['maxMs']>10 else '合格')
P
```

3. 合格: 終わりの行が「合格」。中身は、終わりの記録に `from`・`to` があり、駅間つきで上がった記録が 2 つ以上（駅間の読みが、測っている間に走った）、本数の足りない段が無く、最大が 10 以下（この線は駅間の仕事だけのもので、E2 の 5 は変えない）。「決められない」は、駅間の読みか本数が足りず、測れていないことを指す（不合格ではない）。
4. 10 を超えたら、先に、重いのが駅間の読みかを見る: 判定の出力で、最大が伸びたのが、記録が上がっている段（100.5 に届くまで）か、そのあとか。そのあとなら駅間の読みではない（駅間の読みが無くても最大 5.02 の記録がある。数字は遅れて載るので、届いた直後の 1・2 段は決め手にしない）。

どの回も、ログに ERROR が無いこと（`$T log --grep ERROR`）。
