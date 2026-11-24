# 処理時間の計測（perf_meter）— ゲーム内で確かめること

AoM の機能ごとの重さを、改善が要るかどうかの指標として月ごとに出す仕組みです。測るのは AoM（`content/core/perf.lua`）、書き出すのは記録 MOD `hummer_telemetry`（`content/telemetry_perf.lua`）、見るのはビューワーの「重さ」タブです。

## 何を測るか

| 側 | 種類（`kind`） | 入口 |
|---|---|---|
| ゲームスクリプト（`gs`） | `update`、`event:<イベント名>`、`onDisable` | `core/dispatch.lua` の `guarded`（各機能の handler） |
| GUI（`gui`） | `gui.update`、`gui.event` | 同じ `guarded` |
| GUI のカード | `render`、`cb.<stage>`（`read`・`click`・`mount` …） | `core/plugin_guard.lua` の `render` / `callback`（機能名ではなくプラグイン名 `AoM_...`） |
| 読み込み（`load`） | `modifier:<種類>`、`preRun`、`postRun` | `core/dispatch.lua` の `safeStep` / `runPreRun` / `runPostRun` |
| 全体（機能名 `_all`） | 上と同じ | エンジンの呼び出し1回の全体（state の読み書き・コアの処理を含む）。`_all` − 各機能の和 = コアの分。カードの `render` / `cb.*` はエンジンの GUI の呼び出しの外で走るので `_all` に入らない（ビューワーの GUI の合計は `_all` + カードの行） |

- 機能 × 種類ごとに、ゲームの月ごとの回数・合計 µs・最大 µs をメモリで足すだけ（平均 = 合計 ÷ 回数）。1回ごとの記録は取りません。
- 時刻を読むのは各呼び出しの入口と出口の2回だけ（`api.type.Clock:getTime()`、µs）。
- 月が終わると、ゲームスクリプトのワーカーはその月をセーブの state（`core.perf.months`、直近3か月。それより古い月が遅れて届いたら捨てる）に足します。ワーカーは `PERF_CHECK_EVERY`（25）回の呼び出しごとに月を見るので、月の境目の数回分は前の月に入ることがあり、手渡しも遅れます。GUI は自分の Lua の共有の表（`string.__hummer_aom_perf`。普通の添字で読み書きする。ゲームの MOD の環境には `rawget` / `rawset` が無い、2026-11-16）に月を閉じ、ゲームスクリプトにスクリプトのイベント（`perf_meter.gui`）で送ります。ゲームスクリプトは `perf_meter` の state（`f.perf_meter.gui`）に足します。送った包みは、state に入ったこと（`sid`・`seq`）が見えるまで GUI が持ち、600 回の呼び出しごとに送り直します（読み込み直後はゲームスクリプトがまだイベントを購読していないことがある）。同じ包みが二度届いても一度しか足しません。記録 MOD は別の MOD なので、GUI の共有の表は読まず、どれも AoM の state から読みます。
- 記録 MOD は月が変わったときに直近の月を全部送り直し、ビューワーは同じ側と月の新しい記録で置き換えます。ゲームスクリプトの月は、何か月か後の送り直しで数字が増えることがあります（`hand_ins` = 手渡しの回数。「細かい計測」がオフならワーカーの数に近い）。
- 読み込み時の分は、postRunFn がロードマーカー（`core/aom_load_marker.res`）に載せ、GUI が受け取って同じイベントでゲームスクリプトに送ります（`f.perf_meter.load`、読み込みごとに1回）。GUI の読み込みの行にも `load perf: N calls, X ms (top: ...)` と出ます。

### 設定

| 設定 | 既定 | 中身 |
|---|---|---|
| AoM「処理時間の計測」 | オン | オフにすると時計を一切読まず（読み込みの行も `clock=none` のまま）、セーブの `core.perf` と `f.perf_meter`（GUI の月・読み込み時の報告）も消す。オンの間は直近3か月分と最後の読み込みの報告がセーブの AoM の state に入る |
| AoM「処理時間の計測」の「細かい計測」 | オフ | オン: 2 ms を超えた呼び出しを1回ずつログに書く（`[AgeOfMobility] perf <機能> <種類> ms 3.1 > 2`、Lua の状態ごとに月に50行まで）。ゲームスクリプトは月の途中でも（ワーカーごとに約250回の呼び出しに1回）state に渡す。その分 state 全体の書き戻しが増えるので、調べるときだけ |
| 記録 MOD「重さの記録の間隔」 | 毎月 | 毎日: ゲームの1日ごとにも送る。月の途中の分が日ごとに増えるのは、AoM の「細かい計測」がオンのときだけ（GUI もゲームスクリプトも、AoM の state に入った分しか送れない） |

## 時計の根拠

- `os.clock` は使わない（Linux ではプロセス全体の CPU 時間）。
- `api.util.getApplicationTime` は使わない。GUI でしか使えず（tealdef: "Only available in GUI thread"）、フレームの中で値が変わらない（2026-11-16、テレメトリの段ごとの時間が全部 0 ms になったことで確認）。
- `api.type.Clock`: tealdef（`api/tealdef/api/type.d.tl`）に "A very precise clock"、`getTime` は "elapsed time since clock construction in microseconds"。square_* 系 MOD の SQPERF が、ゲームスクリプト（`Sim Pool N` / `Load Game Pool N`）と GUI で `timer=clock` を使い、`ms=5.3`・`13.4` のような ms 未満の値を stdout.txt に出している（2026-10-30〜11-15 のログ）。
- カードの描画は react の並列の段（Main Pool のワーカー）で走ることがあり、そこで `api.util.getApplicationTime` はプロセスごと落ちる（2026-11-15、外部の開発用の道具で起きた件）。Clock はそこでも安全（SQPERF の findings「Timers and threads in GUI contexts」2026-10-10）。カードの計測は Clock とログしか呼ばない。
- 分解能と1回の計測の重さは、Lua の状態ごとに最初に1回測り、読み込みの行に出します（下の #1・#2）。

## 計測そのものの重さ（見積もり）

- 1回の計測 = `getTime` 2回 + 表への足し算。SQPERF の記録では `getTime` は約 0.07 µs。PUC Lua 5.2 の表の更新を足して、1回あたり 0.3〜1 µs の見込み（実測は読み込みの行の `cost=`）。
- 例: ゲームスクリプトの呼び出しが秒間 50 回・機能 10 個なら、秒間 550 回 × 0.5 µs ≈ 0.3 ms/秒（1コアの 0.03%）。GUI は 60 fps × (update のある機能 + 1) 回。
- 月の区切り（ワーカーごとに25回に1回の日付の読み取りと、月に1回の state への書き込み）と、記録 MOD の 10 フレームに1回の日付の読み取りが加わる。
- ビューワーの「計測そのもの」は「回数 × 1回の重さ（`calib_us`）」で出します。セーブの state が `core.perf` の分だけ大きくなり、state を読み書きする呼び出しが少し重くなる分はここに入らず、`_all` に入ります（3か月 × 機能 × 種類の小さな表）。
- 割合の分母: ゲームスクリプトは「ゲームが進んでいた実時間」（止まっている間は走らない）、GUI と記録 MOD は一時停止込みの実時間（止まっていてもフレームは回る）。
- 記録 MOD 自身の重さは guiUpdate の本体だけで、月の区切りでの送り出し（月に1回）は入りません。
- セーブに残った前のセッションの月も、新しい記録（run）に送られます（その月の実時間は無いので割合は空）。「細かい計測」オンで月の途中にセーブした場合、読み込み直した同じ月には前のセッションの分も入ります。

## 準備

1. AoM と記録 MOD を有効にし、AoM の設定で「処理時間の計測」をオンにする（初期値はオフ、D-20261119-19。ほかの設定は既定のまま）。ビューワーを起動する（`viewer.py` を更新したら起動し直す）。
2. テスト用のセーブを読み込み、速度 1〜4 倍で 2〜3 か月進める。窓（産業・町・車両・路線）を何度か開く。

## 確かめる点

| # | 見るところ | 期待 | 違ったとき |
|---|---|---|---|
| 1 | stdout.txt の `[AgeOfMobility] game running v1 ...; perf on clock=api.type.Clock res=...us cost=...us/call` | 読み込みごとに1行。`res` が 1 µs 前後（ms より十分細かい）、`cost` が 1 µs 未満 | `clock=none`: ゲームスクリプトで Clock が作れない（回数だけになる）。`res` が 1000 µs 以上: ms の分解能がない → 報告 |
| 2 | `[AgeOfMobility] GUI running v1 ...; perf on clock=api.type.Clock res=... cost=.../call shared=string; load perf: N calls, X ms (top: ...)` | 同上（GUI）。`shared=string`、`load perf` の回数が数千 | `shared=local (...)`: string 表に書けない（カードの数が GUI の数と分かれる）。`load perf: none`: マーカーに読み込み時の分が無い |
| 3 | `[Telemetry] probe gui: lua=Lua_5.2 debug=table sethook=function gethook=function getinfo=function ... count_hook_fired=N/20000_iter clock=api.type.Clock res_us=... appTime_step_ms=0.000 over clock_ms=2.00` | GUI で1回。`appTime_step_ms=0.000` なら application time はフレームの中で止まっている（Clock は 2 ms 進む） | `debug=nil` / `sethook=nil`: debug ライブラリが無い → 抜き取りの計測は作れない。`hook_already=...`: ゲームか他の MOD がフックを使っている（値を報告） |
| 4 | `[Telemetry] probe game script: ...` | ワーカーごとに1回（数行）。`appTime=nil`、`clock=api.type.Clock` | 値を報告 |
| 5 | `src=` | フックが見る source の名前（MOD のパスが入っているか） | `src=[C]` や `=?` だけなら、MOD ごとに分けられない |
| 6 | ビューワーの「重さ」 | 月が変わると KPI と「実時間に対する割合」に点が出る。ゲームスクリプトの点は1〜2か月遅れて増えることがある | 何も出ない: SQL `SELECT * FROM raw WHERE k LIKE 'perf%' LIMIT 5`。`perf` の `side=gs` が無い: state の `core.perf` が書かれていない（「細かい計測」をオンにして1日進め、もう一度） |
| 7 | 「機能ごと」の表 | `_all` を除いた機能が並び、カードを開いた機能は `AoM_...` の `render` が出る | カードの行が無い: カードの描画が別の Lua の状態で動いている（GUI の共有の表が見えない） |
| 8 | 「読み込み時」 | modifier の行（`modifier:loadModel` など）、回数が数千 | 空: postRunFn がマーカーに載せられなかった（stdout の `load marker not written`）、またはモディファイアが別の状態で動いた |
| 9 | 「記録 MOD 自身」 | 実時間比が 1% 未満 | 大きい: 「収支」などの月の段の多い月かを `month_end` と照らす |
| 10 | 「細かい計測」オン | 2 ms を超えた呼び出しだけ `[AgeOfMobility] perf ... ms N > 2` が出る（月に Lua の状態ごと 50 行まで） | オフのときに出たら不具合 |

## debug フックを使った抜き取りの計測（案だけ。#3 で使えると分かった場合）

- 設定（記録 MOD の「抜き取りの計測」、既定オフ）でオンにしたときだけ、GUI とゲームスクリプトの各 Lua の状態で `debug.sethook(f, "", N)` を掛ける（N = 1万〜10万命令ごと）。
- フックの中では `debug.getinfo(2, "S").source` を1回読み、source の先頭（`<modId>::/...` か mod のフォルダ名）を MOD 名に直して数える（表への足し算だけ。文字列の加工は source ごとに1回、結果を表に覚える）。
- 数は月に1回、ゲームスクリプトは state（ワーカーごと）、GUI は共有の表から記録 MOD が読み、`sample` 記録（MOD ごとの命令数の割合）として書く。割合なので時計は要らない（命令数の抜き取りは「どの MOD の Lua が多く動いたか」で、C++ の中の時間は入らない）。
- 他のフックが既に掛かっていたら（`gethook` が値を返したら）、掛けない（ゲームの監視や他の MOD の邪魔をしない）。
- 重さ: N = 1万なら 1万命令に1回の C 呼び出し + getinfo。最初は N を大きくし、記録 MOD 自身の重さ（`perf_month`）で増え方を見てから下げる。
