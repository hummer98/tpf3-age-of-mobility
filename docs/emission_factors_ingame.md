# emission_factors（公害の係数）ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'emission_factors' stdout.txt` で、この機能の行がすべて出る。

## 1. 包みが掛かったか（読み込み時）
- `[AgeOfMobility] emission_factors: wrapped <fileName>: updateScript -> hummer_age_of_mobility::/features/emission_factors/emissions.script@update (factors on)`
  が、ゲームスクリプトを読む Lua 状態ごとに出る。機能を切っていても包む（7 章の書き込みのため）。そのときは末尾が `(factors off)` で、update はバニラに本物の state を渡し、係数と 6 章の掃除はしない。`WARNING not wrapped ...: another mod's updateScript ...` なら別の MOD がバニラの update を置き換えている（その MOD を優先し、包まない。緑化は効いたまま）。出なければ modifier が当たっていない（fileName の形が `game_mechanics/emission/emissions.gs` で終わらない可能性。ログの他の行から実際の名前を探す）。
- `WARNING cannot load the vanilla emissions update ...` か、ゲーム自身の `Error while accessing script function` が出たら、バニラの update を util.useFn でも ug_require でも読めていない。その Lua 状態では公害（産業・駅・車両基地・倉庫すべて）が更新されない（値は最後のまま、60秒ごとに再試行）。すぐ機能をオフにして報告する。
- **更新が回っていること**は必ず確かめる（"wrapped" の行は読み込み時に出るだけで、ゲームスクリプトが動いたことは示さない）: 試験の設定で 3. の P・Q が月ごとに稼働状態に合わせて動くこと、駅の公害が利用に応じて変わること。
- `WARNING cannot read the mod's saved data ...` は AoM のセーブデータ（`hummer_age_of_mobility::/age_of_mobility.gs` の GAME_SCRIPT）が読めないとき。係数は効かないが、緑化の無視は効く。

## 2. 緑化済みの産業（係数はすべて 1 のまま）
- 月1行: `month N: industries with a factor ~= 1: 0; vanilla greenify ignored: K (records R, e.g. <番号>...)`。K が有効な緑化の記録の数（無効にした産業の数）。
- 緑化済みの産業の番号（e.g. の後）で、緑化前の公害に戻っているかを見る: その産業の EMISSION_EMITTER.pollutionPower（サブ構築物の合計）が、機能オフのとき（=バニラ、緑化で ×0.1。build 40459 の emission_config.tl 32 行 emissionReductionPerEcoLevel = 0.90）の約10倍。
  - オフ／オンの比較は、設定を変えてロードし直す（設定はロードごとにしか変わらない）。
- 緑化のツールは、この機能がオンなら greenify_off がオフでも報酬とメニューに出ない。
- 注意: バニラの産業の窓・通知・Industry Pollution Display は本物の記録を読むので、緑化のアイコンや表示は残りうる（値は元に戻っている）。

## 3. f = 0.5 / 1.5 の効き方（試験の設定）
0. AoM の設定「開発用の試験の機能」（`dev_tests`、初期値オフ）をオンにする。オフのままだと試験の係数は効かず、`test <番号>` の行も出ない。リモート操作ツールでは `--param hummer_age_of_mobility:dev_tests=2`。
1. 設定画面の「（開発用）試験: 係数」を ×0.5、「（開発用）試験: 産業の番号」の各桁で対象の産業の番号を入れてロード。番号は月1行の e.g. か、対象が見つからないときの `test <n>: no such industry; N industries, e.g. <番号> <名前>, ...` から選ぶ。
2. 月1回 `test <番号> (<名前>): factor 0.5, emitters k pollutionPower P noisePower Q (vanilla x0.5)` が出る。
3. 試験オフのときの P・Q（同じ産業、同じ稼働状態）と比べて ×0.5（×1.5 なら 1.5 倍）になっていること。稼働状態（生産中・出力在庫が満杯）で P は変わるので、同じ月の近い時点で比べる。騒音（Q）にも同じ倍率が掛かる（バニラの ecoFactor と同じ）。
4. 反映は最大 10 秒（各 Lua 状態が係数を読み直す間隔）＋バニラの更新（5更新に1回）。産業が建て替えられる（リビジョンが変わる）と、次に読み直すまで最大 10 秒はバニラの値に戻る。
5. 終わったら「（開発用）試験: 係数」と「開発用の試験の機能」をオフに戻す。

## 4. 重さ
- 追加の仕事: 係数を書く機能（factors.SOURCES）に industry_upgrades が入ったので、各 Lua 状態で 10 秒に1回、AoM のセーブデータの写しを読む（SOURCES が空で試験もオフなら読まず、proxy を挟むだけ）。試験がオンのときは、そのうえ試験の1件のリビジョン読み。月1行のために AoM の側から月1回、公害計算の state を読む。
- 係数のある産業が 1000 を超えると `industries with a factor N > 1000` が出る。
- 港の編集で止まる件などと比べるなら、オン／オフで同じセーブを同じ時間動かし、Sim Pool の飽和やコマ落ちに差がないかを見る。

## 5. ゲーム（バニラ）の更新のとき
包むだけでバニラのファイルは上書きしていない。ゲーム（バニラ）の更新で次が変わっていないかを、バニラの前の版のファイルとの差分で確かめる:
- `game_mechanics/emission/emissions.gs.lua` の updateScript（`emissions.script@update`）
- `emissions.script.tl` の update が `state:get().ecoLevels[産業]` をどう読んで ecoFactor にし、公害・騒音に掛けているか。AoM は 1 件を `{entityAndRevision, 段階, 係数}` で渡し、どちらの読み方でも係数どおりになる:
  - build 40460 まで（stable 40444 も）: `{entityAndRevision, 段階}` と読み、`ecoFactor = max(0, 1 - 段階 × emissionReductionPerEcoLevel)`（build 40444 では L184-196, L123-124、40460 では L201）
  - build 40461 から: 3 番目をそのまま `ecoFactor = ecoLevel[3]`（L205）、無ければ `emissionResult.ecoFactor or 1` で 1（L62）
- `emission_config.tl` の `emissionReductionPerEcoLevel`（ゲーム内では ug_require で読み、読めなければ 0.9 = build 40459 の値）
- `scripts/entity_util.tl` の makeEntityAndRevision / entityEquals の形（factors.lua に同じ形で書いてある）

## 6. 直す前の AoM が書いた記録の掃除（D-20261211-01 追記 1）
96aa7e05 より前の AoM は、build 40459 で、本物の公害の state（emissions.gs）を AoM の見せかけの表で上書きしていた。そのセーブには AoM の係数がバニラの緑化の段として残り、産業ウィンドウに「緑化済み」が出る。読み込んだあと、包んだ update の最初の呼び出し（ポーズ中も）で、それだけを消す（`emission_factors/cleanup.lua`）。

- 見分け方: 段が 0 未満か、整数でない記録が AoM のもの。バニラは段 1 しか書かない（`emissions.script.tl` 297、MakeGreen）、古いセーブの写しも整数（`emission_legacy_util.tl` 19〜39）。AoM が書いた段は (1 − 係数) / 0.9（×0.5 なら 0.5556、×1.5 なら −0.5556）。係数が 1 − 0.9k（実際には 0.1。例 公害対策 advanced 0.15 × 4/6）のときだけ段が整数（1）になり、バニラの緑化と見分けられないので残す。いまの AoM の係数は見ない（試験の設定を外したセーブでも消える）。正の整数・0・形の違う記録は残す。
- emission_factors を切ったまま読み込むと掃除されず（設定がまだ読めない読み込み直後も、読めるまで待つ）、残った AoM の段がバニラの緑化として公害の値に効く。機能をオンにして 1 回読み込めば消える。
- version と normalizeEmissionsOnProductivity は、読んだ値のまま書き戻す。消すものが無ければ書かない（新しいゲーム・上書きされていないセーブ）。Lua 状態ごとに、読んで何も無いと分かるまで（書くのは最大 3 回）。
- ログ（消したときだけ 1 行）: `emission_factors: removed N old AoM records from the vanilla greenify state (industries <番号> ...); kept K`。書いても消えないときは `WARNING the mod's old records are still in the emissions state after 3 writes: N left`。
- 読む口（読むだけ、D-20261130-15。GUI の `eval` でも `eval --gs` でも同じ本物の state を読む）:
  ```
  eval 'return require("hummer_age_of_mobility::/features/emission_factors/cleanup.lua").inspect()'
  ```
  返るもの: `records`（本物の ecoLevels の数）、`aom`（まだ残っている AoM の記録の産業。掃除のあとは空）、`kept`（残した記録 `{industry, level, reason}`。reason は `whole level (vanilla greenify)`・`level 0`・`not a record`・`level not a number`）、`version`、`normalize`、`ecoLevels`（欄があるか）、`last`（その Lua 状態で消した `{removed, industries, kept, at}`。掃除を走らせた Lua 状態（Sim Pool）でしか入らない。GUI の eval でも、ゲームスクリプト側の eval でも nil【計測、E-20261211-emission-cleanup】。消したことは、ログの removed の 1 行で見る）。状態が読めないときは `state` に理由。
- 合格の見方: 上書き済みのセーブ（probe-emission40459-aom）を読み込み、`aom` が空、`kept` に AoM の産業（16512）が無い、ログに removed の 1 行、産業ウィンドウの頭に緑化の知らせが出ない。保存して読み直しても `aom` が空のまま、removed の行は出ない。緑化済みのバニラのセーブ（probe-emission40459-vanilla）では 16534 が `kept` に残り、removed の行は出ない。
- この eval は E-20261211-emission-cleanup（build 40459）で動かした。`aom`・`kept`・`version`・`normalize` は読め、`last` は上のとおり nil だった。掃除のあと、産業ウィンドウの緑化の知らせはすぐ消える。地図の葉の印は、一時停止の間は残り、時間が進むと消える【計測】。

## 7. 町の公害の評価を build 40459 の式に保つ（D-20261211-08）
町の公害の評価（`town_util.tl` getRatingPollution、build 40459 の 355〜359）は、本物の公害の state の `normalizeEmissionsOnProductivity` が true なら町の面積を max(面積, 5 km²)（上限なし）、false か state が無ければ min(面積, 10 km²) で割る。本体は、読み込みのとき handleLegacy で version が 3 でない state（40459 で始めたゲームは version が nil のまま）を `emission_legacy_util.tl` の updateLegacyState に通し、3 より前なら normalize を false にする。機能がオンのとき、AoM の包んだ update ではバニラの update の set() は捨てられるので、新しいゲームでも normalize は nil のまま。オフのときはバニラの update が nil の normalize を true にするが、version は付けないので、読み直すと古い式に戻る。

- この書き込みは、emission_factors の入・切によらず効く（D-20261211-08 追記 1）。そのため包み（1 章）は、機能を切っていても掛ける（機能の `alwaysModifiers`）。切っているときは、包んだ update が係数と掃除（6 章）をせず、バニラの update に本物の state を渡す（緑化はバニラどおり）。
- AoM は、包んだ update の呼び出しごと（ポーズ中も）に本物の state を読み、normalize が true でないとき、または version が nil か 3 より前のときだけ、`normalizeEmissionsOnProductivity = true` と `version = 3` を書く（`emission_factors/normalize.lua`）。build 40459・40460 では、version 3 なら次の読み込みで handleLegacy は何もしない（40461 は下の注）。ecoLevels には触らない。
  - version が nil か 2 より前で ecoLevels が入っているときは、version を変えず normalize だけ書く（その段の変換は updateLegacyState だけがする）。version が 3 より上なら変えない。
  - 掃除（6 章）が書いた呼び出しでは書かず、次の呼び出しで書く（1 回の呼び出しで書くのは 1 回）。
  - 書いても読み直すと直っていない（normalize が true でない、または version が書いたとおりでない）、が 3 回続くと警告を 1 行出し、60 秒あけてやり直す。読み書きに失敗したときも同じ（update は止めない）。
- 書いたことは、本物の state の `aomNormalize` に残す: `{at, gameTime, fromVersion, fromNormalize, version, writes}`（`at` は実時間の秒、`gameTime` はゲームの時刻 ms、`from…` は書く前の値の文字列、`writes` はそのセーブで書いた回数）。
- ログ（書いたときだけ 1 行）: `emission_factors: town pollution rating on the 40459 formula: normalizeEmissionsOnProductivity <前> -> true, version <前> -> <後>`。警告は `WARNING the emissions state is still off the 40459 rating formula (normalizeEmissionsOnProductivity <値>, version <値>) after 3 writes`・`WARNING cannot read / cannot write the emissions state to keep the town pollution rating formula`。
- emission_factors を切っているとき、包んだ update の中でバニラの update はこの書き込みのあとに走る。バニラの update は normalize が nil のときだけ書くので、書き込みのあとは何も書かない。
- 読む口（読むだけ。GUI の `eval` でも `eval --gs` でも同じ本物の state を読む）:
  ```
  eval 'return require("hummer_age_of_mobility::/features/emission_factors/normalize.lua").inspect()'
  ```
  返るもの: `on`（normalize が true か）、`version`、`normalize`、`mark`（上の `aomNormalize`。書いたことが無ければ nil）、`last`（その Lua 状態で最後に書いたもの。update を走らせた Lua 状態でしか入らない）。状態が読めないときは `state` に理由（`on` は false）。
- build 40461 からは本体の version が 4（`emission_legacy_util.tl` 6）で、新しいゲームは initNewGame が version 4・normalize true を書く。AoM の書き込みより先にそれが走れば、AoM は何も書かない（version 4・`mark` が nil で合格）。AoM の書き込みが先なら version 3 のまま残り、次の読み込みで handleLegacy が version 4 にして、全部の記録の 3 番目に 0.2 を書く（AoM は version を 3 のまま置く。理由は normalize.lua の頭のコメント）【ソース、未計測】。
- 合格の見方（build 40459・40460）: 新しいゲームで時間を進めたあと `on` が true・version 3・`mark.fromVersion` が `nil`。保存して読み直した直後（ポーズのまま 1 回でも update が回ったあと）も `on` が true で、ログに `Updating legacy emission state` が出ない。読み直す前に version 3・true だったなら `mark.writes` は増えない。
- 機能を切ったときの見方: 設定で「公害の係数」をオフにして新しいゲームを始める（または読み込む）。ログの包みの行の末尾が `(factors off)`。上の eval で、時間を進めたあと `on` が true・version 3・`mark` あり（新しいゲームなら `mark.fromVersion` も `mark.fromNormalize` も `nil`。AoM の書き込みがバニラの update より先に走るため）。保存して読み直しても `on` が true のまま。6 章の掃除の行（`removed ... old AoM records`）は出ず、緑化済みの産業は緑化のまま（2 章の、機能オフのときの値）。

## 8. AoM のブースターの段を本体に見せない差し替えと守り（D-20261214-10）
どのブースターでも、動いていると本体の排出の段が 1 つ上がる（`emissions.script.tl` 172〜182、build 40461）。AoM の公害対策と増産もブースターなので、段が上がる。40459 から加工産業の段 2→3 は公害 ×1.5（250 → 375）・騒音 ×2（20 → 40）と分かれ（40444 は両方 ×2）、係数は 1 つで公害と騒音の両方に掛かる（同 139〜140）ため、係数で段を戻すやり方では騒音が狙いの 1.33 倍になっていた。

- 差し替え（`emission_factors/swap.lua`）: 包んだ update が本体の update を呼ぶ直前に `api.engine.util.industry.getIndustryProductivityInfo` を AoM の関数に入れ替え、終わったら（本体がエラーでも）戻す。AoM のブースターだけが動いている産業（セーブの `industry_upgrades` の `swapFactors` にある産業）にだけ `boostFromRule = false` を返し（producing と boostFromPersonCapacity はそのまま）、その産業には `swapFactors` の f（段階の f、増産は × B）を渡す。ほかの産業は本体の答えのまま、`emissionFactors` の係数のまま。本体の式は本体のまま使う（D-20261116-49）。機能が切ってあるときと、一時停止（dt = 0）のときは差し替えない。対象が 0 のときも入れ替えない。
- 差し替えられないとき: `api.engine.util.industry` か関数が無い・代入が例外・読み直しが例外・代入が付かない（読み直すと別の関数）・戻しの失敗、のどれかで、その Lua 状態では以後差し替えず、段の比つきの係数（`emissionFactors`、公害と騒音の厳しい方。industry_upgrades_ingame.md「仕組みの要点」）で動く。ログはその Lua 状態で 1 行だけ: `emission_factors: WARNING booster step swap not used in this Lua state: <理由> (the factors with the step ratio from now on)`（ERROR の段ではない）。戻せずに残った AoM の関数は、update の外では本体の答えをそのまま返し、次の差し替えで包み直すこともない。
- 守り（`emission_factors/guard.lua`、月の見回り）: emission_factors のゲームスクリプトが毎月、差し替えの対象の産業（最大 200）の EMISSION_EMITTER の和を、本体の式の写しで出した 2 つの見込みと比べる。「効いた形」= AoM のブースターを数えない段 × f、「効いていない形」= 本体の答えのまま（boostFromRule を数えた段）× f。写す式は build 40464 のもの（`emissions.script.tl` 113〜148・174〜216）: 段 index = (1 + producing + boost + workers) ×（出力の在庫が満杯なら 0.5）で、サブ construction ごとの段（`emission_metadata`）を本体と同じ補間で読み、その値に重み（`industry_spawn_util.tl` の getStockListSizeFactor ÷ defaultIndustryProductivity。モジュールが無い stable 40444 では 1）× f × missionEmissionsScriptFactor を掛ける。重みは段 index に掛けず、出力（公害・騒音）に掛ける（40464 から。40459〜40462 は index に掛けていたが、その式は写さない。stable 40444 は重み 1 なので、どちらでも同じ）。写しは見張りのためだけで、出す値は本体の update が決める。
  - 判定: 公害か騒音で、2 つの見込みが 10% を超えて離れていて、実際の値が効いた形から 10% を超えて外れ、効いていない形の方に近い産業があれば、その月は「ずれ」。見込みが 10% 以内で並ぶ産業（止まっている・本体の答えに段が無い）・出力在庫が満杯の産業・読めない産業は数えない。
  - ずれが見回り 2 回続くと、セーブの emission_factors の `swapGuard.off` を立て、ログに 1 行: `emission_factors: WARNING booster step swap given up for this save: industry <番号>: pollution <実際> noise <実際>, swapped <見込み> / <見込み>, not swapped <見込み> / <見込み> (2 looks in a row); the factors with the step ratio from now on ...`。以後、どの Lua 状態も差し替えず（最大 10 秒で読み直す）、段の比つきの係数で動き、このセーブでは見回らない。機能を切ると記録ごと消える。誤って落ちたときの害は「公害が狙いより効きすぎる」側。
- セーブの欄:
  - `industry_upgrades` の `swapFactors`: `{ [産業の番号の文字列] = f }`。AoM のブースターだけが動いている産業だけ（5 秒ごとの係数の読み直しで書く）。f が 1 の産業（原料産業の食料が労働者なしで動いている）も入る。
  - `industry_upgrades` の `emissionFactors`: これまでどおりの係数（差し替えが効かないときの値。段の比つき）。
  - `emission_factors` の `swapGuard`: `{ formula, off, why, offMonth, streak, month, last }`。`formula` は書いたときの見張りの式の印（`guard.FORMULA`、いまは 2 = build 40464 の式）。印が今と違う（無い）記録は、どの Lua 状態も無いものとして読み（`off` が立っていても差し替える）、ゲームスクリプトが次の見回りで `off`・`streak` ごと捨てて見回り直す。捨てたときにログに 1 行（1 回だけ）: `emission_factors: booster step swap guard: the record of another emission formula (<印>, off <true|false>) dropped; looking again with formula 2`。古い式の見張り（40464 の本体で重みを index に掛けた見込み）が誤って立てた `off` を残さないため。`last` は最後の見回りの `{ month, targets, counted, off, ok, same, full, unreadable, industries }`（数はそれぞれの産業の数。`counted` = ok + off）、`industries` は比べた値（ずれた産業を先に最大 8 つ）: `{ e, verdict, p, q, effP, effQ, notP, notQ }`（p・q は実際の公害・騒音、eff… は効いた形、not… は効いていない形）。
- 読む口（読むだけ、D-20261130-15。GUI の `eval` でも `eval --gs` でも、保存の表を読む）:
  ```
  eval 'return require("hummer_age_of_mobility::/features/emission_factors/swap.lua").inspect()'
  ```
  返るもの: `off`（差し替えをやめたか）、`why`、`offMonth`、`streak`（ずれの続いた回数）、`month`・`last`（上の swapGuard の最後の見回り）、`formula`（記録の式の印）・`guardFormula`（いまの印、2）・`staleRecord`（印の違う記録が残っていて、まだ捨てられていないとき true。そのとき off などは空として返る）、`targets`（いま差し替えの対象の産業の数）、`tolerance`（0.1）、`strikes`（2）、`state`（その Lua 状態の `{ swaps, replaced, unreadable, broken, lastAt }`。update は Sim Pool の Lua 状態で走るので、probe の eval の状態では 0 のまま）、保存の表が読めないときは `unreadable` に理由。
- 合格の見方（build 40461 での値。40464 では重みが出力に掛かるので変わる。測り直し待ち。aom-design-eco-0、れんが工場 15757 の公害対策 Lv1。f 0.7 = D-20261215-01）: 公害 172.36・騒音 13.80（±1%。f 0.8 のときは 196.98 / 15.77）、製材所 14193（対策なし）は 206.86 / 16.76 のまま、ログに ERROR が無い。2 か月以上進めて `off` が false、`last.industries` の 15757 が `verdict = "ok"`、`effP`・`effQ` が実際の値と並ぶ。物資を切ったあと、段 2 のバニラの値（246.23 / 19.72）に戻り、途中で 114.91 のような狙いより低い値（f 0.8 のときは 131.32）が 2 日以上出ない。
- 本体の版: 40444 も getIndustryProductivityInfo を update の中でグローバルの api から引く（`emissions.script.tl` 153〜154）ので、同じ差し替えが効く見込み【ソース】。版で分ける所は無い（重みのモジュールの有無だけ、あるかどうかで見る）。
