# industry_unlock（新しい産業は町のピラミッドで解禁）ゲーム内で確認する手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'industry_unlock' stdout.txt` で、この機能の行が出る。

前提: 新しいゲーム（1900 年から）。ファイルを足したので、ゲームを再起動してからロードする（CONTRIBUTING「メンテナー向け」）。試験用イベントは「開発用の試験の機能」がオンのときだけ効く（`--param hummer_age_of_mobility:dev_tests=2` を付けて読み込む）。

## 1. 読み込み
- 経済のファイルごとに 1 行: `industry_unlock: <経済のファイル>: vanilla keeps Lv0, AoM's slots 5=COM,7=IND,9=COM,11=IND,12=COM,...`。Lv12 からの段は late_level_demands の設定のもの（オフなら 11 まで）。

## 2. 試験用イベント（ゲームスクリプトのイベント、id `hummer_age_of_mobility`）
- `industry_unlock.report_test`（param なし）: 1 行（長いときは 950 字ごとに切れる）
  `industry_unlock: report: height H (now N), done D; unlocked <品目,...>; next h<高さ> <品目,...>[ (next month)]; targets <対象の品目>; slots com <枠の開くレベル> ind <...>; <町> <id> Lv<L> com <数>/<枠> [<品目>] ind <数>/<枠> [<品目>]; ...`
  - H は記録した高さ（下がらない）、N は今の町から計算した高さ、D は解禁を済ませた最後の高さ（4 で始まる）。
  - 町はレベルの高い順。`com 2/1` のように数が枠より多いのは、前借りした町。
  - 行の終わりに表の版と中身: ` config v<版> share 0.8 max 8; 5=5,4,3,2,1,1,1,1; ...; tier 5=2,...;`
- `industry_unlock.raise_test`（param なし）: 記録の高さを 1 つ上げる（高さ 5 より下なら 5 に）。行 `raise_test: height set to H; its unlock comes with the next month's look`。解禁は次の月の初めの見回り（町を育てずに解禁の月を作るため）。12 より上には上がらない（`at its top already`）。
- `industry_unlock.level_test`（param `{"town":<町の id>,"level":<L>}`。level を省くと今の +1。30 まで）: 足りない経験値を、バニラ自身のイベント `Towns` / `_debugAddExperience` で送る。バニラが次の更新（ゲームが進んでいる間）で町を上げ、レベルアップの知らせと花火、レベルアップのときの需要の追加（下の 3 章の 2）を自分で行う。行 `level_test: <町> (town <id>) LvA -> LvB asked (+N experience); cargo delivered: yes|no; ...`。すでにそのレベルなら `is LvA already, nothing sent`、id が読めないと `needs a town's id ...`。
- オフのとき: `dev_tests: industry_unlock.raise_test ignored: the development test tools are off ...` の 1 行で断られる（Lua 状態ごとに 1 回）。

## 3. 解禁の月（e2e）
1. `report_test` で今の状態を記録する。
2. `raise_test` を 1 回送り、ゲームを進める（速度 1 以上。止めたままだと何もしない）。
3. 次の月の初めに出る行:
   - `town pyramid: height A -> B (...)`（町が育ったときだけ。raise_test では出ない）
   - `needs of <町> (town <id>): +<足した品目> -<外した品目>[ (borrowed a slot: <品目>)]`: 命令を送った町ごとに 1 行。1 か月に 1 町 1 行まで。
   - `unlocked <品目> (tier T) at height H, <町> (town <id>) reached LvL` または `..., a height reached before`（2 段以上上がって翌月に回ったもの・raise_test のもの・前の見回りからレベルの上がった町が無いもの。町を名指しするのは、前の月からレベルが上がった町だけ）。最後の品目なら `; every cargo is unlocked now`。行の終わりに知らせの形: `; notice sent, town named`（町の名前入り）／`; notice sent, no town named`（品目だけ）／`; notice not sent`（送れなかった）。
4. 確認すること（設計の 5 章の 3）:
   - 知らせ「新しい産業」が 1 回出る。画面での見分け: 町の名前入りは本文が「<町> が Lv<L> になり、<品目> が解禁されました。」で始まり、品目だけのものは「<品目> が解禁されました。」で始まる（英語は「<town> has reached level ...」と「<cargo> is now unlocked ...」）。最後の品目なら「これで、すべての貨物が解禁されました。」が続く。
   - 解禁の月か翌月に、その品目の連鎖の産業が地図に出る（`Attempting to spawn new industry due to new cargo demands` の行。リモート操作ツールの産業の一覧で数）。
   - `report_test` で、付けた需要（前借りの分も）が残っている。
   - Lv5 に届いた町に、バニラが需要を足していない（解禁された品目でない品目が Lv5 からの枠に入らない）。
5. 付けた需要が 1 か月たっても町に無いとき: `town <id> does not demand <品目> a month after the command; sent again if its slot is free`。

## 3-2. バニラのレベルアップと、Lv0 だけにした需要の表（e2e）
バニラ（`game_mechanics/towns/town_growth.script.tl`）は、町のレベルが上がるたびに `economy.townLevels2CargoInfos` の 0 からそのレベルまでの段を数え、土地の種類ごとの需要が段の数より少ないときだけ 1 つ足す。表を Lv0 だけにしたので、商業・工業の需要が 1 つずつある町には、バニラは何も足さない。ただし、町に一度も貨物が届いていない（`cargo delivered: no`）と、バニラは表を見る前に戻るので、この確認にならない。
1. 貨物が届いた町（`report_test` の町の一覧から選び、`level_test` の行が `cargo delivered: yes` になる町）を使う。月の初めの見回りの直後に送る（同じ月のうちに読むため）。
2. `report_test` で、その町の `com n/枠 [...] ind n/枠 [...]` を記録する。
3. `level_test {"town":<id>,"level":<今の +2 など>}` を送り、ゲームを数日進める（速度 1 以上。月をまたがない）。
4. 確認すること:
   - バニラのレベルアップの知らせが 1 回出る（何段上がっても 1 回で、最後のレベル。需要の追加の判定は段ごとに走る）。この知らせが、バニラがレベルアップを処理した印になる（`report_test` の Lv は経験値から計算するので、経験値が届いた時点で上がって見え、それだけでは処理の印にならない）。
   - 知らせのあとに、もう一度 `report_test`: その町の `com` と `ind` の品目が 2. と同じ（バニラが足していない）。これを主な判定にする。
   - 補助: `Attempting to spawn new industry due to new cargo demands` の行が、この間に出ない（ほかの機能やほかの町でも出ることがあるので、出ても、それだけでは不合格にしない）。
5. 次の月の初めには、この機能の見回りが、上がったレベルの枠に解禁済みの品目を入れる（`needs of <町> ...`）。ピラミッドの高さが上がれば、解禁も起きる。

## 3-3. AoM ウィンドウの町のピラミッド（e2e）
- 「産業の解禁」のセクションは成長のタブの一番上にある（中身と値の読み方は `docs/aom_window_values_ingame.md`）。
- AoM ウィンドウの試験用の表示（GUI のイベント `aom_window.show`）に `{"tab":"growth","from":"pyramid"}` を送ると、成長のタブがこのセクションの見出しから始まる。`"from":"towns"` なら、その下の町の表から始まる。
- ログの行 `aom_window: test view: tab growth, page 1, from fold pyramid`。
- すべて解禁済み（`allDone`）のときと、月の初めの見回りのあとに次の解禁が無いときは、セクションごと出ない。
- この機能がオフのときは見出しが無く、ページは頭から全部出る。

## 4. いちご
- この機能がオンの間、いちごの需要は、この機能の命令に入れて送る（同じ月に 2 つの命令を送ると、あとの命令が前の需要を消すため）。いちごの `demand: strawberries (cargo N) added to ...` の行のあと、同じ秒か、その町がその月にもう命令を受けていれば翌月の初めに、この機能の `needs of <町> ...: +strawberries` が出る。

## 5. 記録（テレメトリ）
- 保存データ `industry_unlock` の欄: `height`（届いた最大の高さ）、`done`、`unlocked`（{ 品目 = true }）、`events`（最近 16 件の解禁: `n, month, year, cargo, tier, h, town, town_id, level`。町を名指ししない解禁は town と town_id が無い）、`month_summary` / `month_summary_prev`（`{ month, v = { height, height_now, heights_v, done, unlocked_n, targets, towns, unlocks, commands } }`）、`next`（{ h, ids, keys, soon }）、`allDone`。
- `v` の欄: `height` は届いた最大の高さ（下がらない）、`height_now` はその月の町から計算した高さ、`heights_v` は表の版（`rules.CONFIG_VERSION`。表の中身は `report_test` の行の終わり）、`unlocked_n` は解禁済みの品目の数（前の名前は `unlocked`）。
