# emission_factors（公害の係数）ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'emission_factors' stdout.txt` で、この機能の行がすべて出る。

## 1. 包みが掛かったか（読み込み時）
- `[AgeOfMobility] emission_factors: wrapped <fileName>: updateScript -> hummer_age_of_mobility::/features/emission_factors/emissions.script@update`
  が、ゲームスクリプトを読む Lua 状態ごとに出る。`WARNING not wrapped ...: another mod's updateScript ...` なら別の MOD がバニラの update を置き換えている（その MOD を優先し、包まない。緑化は効いたまま）。出なければ modifier が当たっていない（fileName の形が `game_mechanics/emission/emissions.gs` で終わらない可能性。ログの他の行から実際の名前を探す）。
- `WARNING cannot load the vanilla emissions update ...` か、ゲーム自身の `Error while accessing script function` が出たら、バニラの update を util.useFn でも ug_require でも読めていない。その Lua 状態では公害（産業・駅・車両基地・倉庫すべて）が更新されない（値は最後のまま、60秒ごとに再試行）。すぐ機能をオフにして報告する。
- **更新が回っていること**は必ず確かめる（"wrapped" の行は読み込み時に出るだけで、ゲームスクリプトが動いたことは示さない）: 試験の設定で 3. の P・Q が月ごとに稼働状態に合わせて動くこと、駅の公害が利用に応じて変わること。
- `WARNING cannot read the mod's saved data ...` は AoM のセーブデータ（`hummer_age_of_mobility::/age_of_mobility.gs` の GAME_SCRIPT）が読めないとき。係数は効かないが、緑化の無視は効く。

## 2. 緑化済みの産業（係数はすべて 1 のまま）
- 月1行: `month N: industries with a factor ~= 1: 0; vanilla greenify ignored: K (records R, e.g. <番号>...)`。K が有効な緑化の記録の数（無効にした産業の数）。
- 緑化済みの産業の番号（e.g. の後）で、緑化前の公害に戻っているかを見る: その産業の EMISSION_EMITTER.pollutionPower（サブ構築物の合計）が、機能オフのとき（=バニラ、緑化で ×0.2）の約5倍。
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
- `emissions.script.tl` の update が `state:get().ecoLevels[産業]` を `{entityAndRevision, 段階}` として読み、`ecoFactor = max(0, 1 - 段階 × emissionReductionPerEcoLevel)` を公害・騒音に掛けていること（build 40444 では L184-196, L123-124）
- `emission_config.tl` の `emissionReductionPerEcoLevel`（ゲーム内では ug_require で読み、読めなければ 0.8）
- `scripts/entity_util.tl` の makeEntityAndRevision / entityEquals の形（factors.lua に同じ形で書いてある）
