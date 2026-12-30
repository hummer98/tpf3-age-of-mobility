# Age of Mobility Rework に機能を足す

Age of Mobility Rework（モビリティの時代、modId `hummer_age_of_mobility`）は「1ファイル1機能」の土台です。機能を足すときに触るのは**自分のファイルと `content/features/index.lua` の1行、公開の説明の行（`tools/generate.lua` の `M.META.features` と `docs/modio_description.md`）だけ**です。
設定画面（`mod.json` の `params`）と翻訳（`strings.json`）は機能ファイルから自動生成するので、手で編集しません。

## ファイル構成

| パス | 中身 | 誰が触るか |
|---|---|---|
| `content/features/<name>.lua` | 機能1つ（返す表の形は下記） | コントリビューター |
| `content/features/<name>/*.lua` | その機能の補助モジュール（任意） | コントリビューター |
| `tests/features/<name>_test.lua` | その機能のテスト（必須、自動で拾われる） | コントリビューター |
| `content/features/index.lua` | 機能の一覧。1行1機能 | コントリビューターは**1行だけ**（`tools/commit_feature.sh` が足す） |
| `mod.json` / `strings.json` / `content/core/build.lua` / `content/mod.script.lua` の `BUILD` 行 / `_metadata/modinfo.json` | `luajit tools/generate.lua` で生成（MOD 全体の名前・説明は generate.lua の `M.META`、`mod.json` の revision は `content/core/version.lua` の版から） | 手で編集しない |
| `content/core/number.lua` | プレイヤーに見せる数字（小数点・桁区切り・%・倍率）の、言語ごとの書き方。画面の文に数字を入れるときは、ここを言語つきで呼ぶ。ログ・セーブ・キーは言語なし | 言語を足す人（`docs/terms_i18n.md` の 3 節とそろえる） |
| `content/translations/<言語>.lua`, `docs/translating.md` | ja・en 以外の11言語の訳（キーは strings.json と実行時の文のキー、訳したときの英語の hash を持つ）。足し方は英語の手引き `docs/translating.md`、足りない訳の一覧は `luajit tools/generate.lua --stale` | 翻訳者（機能のファイルの文は ja・en のまま） |
| `content/core/*.lua` | 土台（登録・設定・state・ログ・ディスパッチ・エンジン補助） | メンテナーのみ |
| `content/mod.script.lua` | preRunFn / runFn / postRunFn、古いコアの検出 | メンテナーのみ |
| `content/age_of_mobility.gs.lua`, `content/age_of_mobility.script.lua` | ゲームスクリプト・GUI スクリプトの入口 | メンテナーのみ |
| `tests/run.lua`, `tests/lua52.lua`, `tests/mock_api.lua`, `tests/core/` | テストハーネス・ゲームの Lua に無い関数の削除・api モック・土台のテスト | メンテナーのみ |
| `tools/feature_template.lua`, `tools/feature_test_template.lua` | 機能とテストのひな形 | 写して使う |
| `M.META.features` in `tools/generate.lua` | MOD 一覧・mod.io の説明に出る、機能ごとの一言（無ければ機能名だけ載り、テストが落ちる。例外は meta_test.lua の `NO_LINE` と隠した機能） | 機能を足す人（1行。commit_feature.sh の追加のパスにこのファイルを足す） |
| `docs/modio_description.md` | mod.io のページの文（en / ja）。どの機能も、en・ja の表に行が要る（例外は上の行と同じ。テストが確かめる） | メンテナー（コントリビューターが機能を足すか機能名を変えたら行を直し、commit_feature.sh の追加のパスにこのファイルを足す） |
| `content/core/development.lua` | 開発版かどうか（リポジトリでは `true`、公開する木では `false`）。作りかけの機能（`hidden = true` と `developing = true`）は開発版でだけ動く（`docs/release.md`） | メンテナーのみ |
| `_metadata/0.png`, `tools/package.py`, `tools/stage.py`, `tests/test_*.py` | 表紙画像（1920x1080）、配布 zip とゲーム内アップロード用のコピー、その道具のテスト（`python3 -m unittest discover -s tests`） | メンテナー |
| `content/core/version.lua`, `CHANGELOG.md`, `tools/release.py` | 版の番号（`mod.json` の revision はここから生成）、変更の記録（英語。変更は `## [Unreleased]` に書きためる。作りかけの機能は、公開するときまで書かない）、release の道具（版を上げ、タグと GitHub の release を作る。`docs/release.md`） | メンテナー。版は `tools/release.py` だけが上げる。CHANGELOG の Unreleased は、変更を取り込む（マージする）ときにメンテナーが書く（`tools/commit_feature.sh` のコミットには入れない。コントリビューターは変更の一言をプルリクエストの説明に書く） |

土台に足りない部品（モックの api、共通の補助関数など）があれば、自分の機能ファイルかテストファイルの中に書き、メンテナーに伝えてください（プルリクエストの説明など）。土台はメンテナーが直します。`content/core/` と `tests/mock_api.lua` は直接編集しません。

## 機能を1つ足す手順

`<name>` は機能 id（英小文字・数字・`_`、先頭は英字、`__` と末尾の `_` は不可。例: `price_index`）。

1. ひな形を写す
   ```sh
   # リポジトリの直下で（ゲームで試すなら <Steam>/userdata/<SteamID>/3493540/local/mods/hummer_age_of_mobility_1 に置く）
   cp tools/feature_template.lua content/features/<name>.lua
   cp tools/feature_test_template.lua tests/features/<name>_test.lua
   ```
   両方の `"template"` を `<name>` に置き換え、使わないフックは消す。
2. 機能を書く（下の「機能ファイルの形」と「守ること」）。公開の説明も書く: `tools/generate.lua` の `M.META.features` に1行（ja / en）、`docs/modio_description.md` の表に en・ja の行を1つずつ。無いとテストが落ち、手順4でコミットできない。
3. 作業ツリーで試すときは、`content/features/index.lua` の `}` の前に1行足す:
   ```lua
   	"<name>",
   ```
   そのあと `luajit tools/generate.lua`（mod.json / strings.json / ビルド id の再生成）と `luajit tests/run.lua`。
   **作業ツリーにある、ほかの機能の作業中のファイルで落ちることがある**ので、合否は次の手順4の結果を正とする。
4. コミットメッセージ（英語、「なぜ」を書く）をファイルに書き、コミットする:
   ```sh
   tools/commit_feature.sh --dry-run <name> /path/to/msg.txt tools/generate.lua docs/modio_description.md   # テストだけ（任意）
   tools/commit_feature.sh <name> /path/to/msg.txt tools/generate.lua docs/modio_description.md [追加のパス...]
   ```
   このスクリプトは、HEAD に「自分のファイル＋index.lua の自分の1行＋その状態から生成したファイル（mod.json / strings.json / ビルド id）」だけを載せた木を作り、その木のきれいな複製で `luajit tests/run.lua` を走らせ、通ったときだけコミットします。作業ツリーにあるほかの機能の行やファイルは入りません。共有の git index（`git add` で積んだもの）も使わないので、同時に何人がコミットしても混ざりません（ロックで1人ずつ）。
   - 対象: `content/features/<name>.lua`、`content/features/<name>/`、`tests/features/<name>_test.lua`、`tests/features/<name>/`、および引数で足したパス。引数で足したファイルは丸ごと入るので、他人の未コミットの行が無いことを `git diff` で見てから渡す。
   - 手で `git add` / `git commit` はしない（index.lua と生成ファイルに他人の行が混ざる）。
   - HEAD と同じ内容なら「nothing to commit」で終わる（空コミットは作らない）。最後に `warning: committed, but the shared git index could not be refreshed` と出た場合もコミットは済んでいる。再実行しない。
   - コミットの作者は git の設定（`user.name` / `user.email`）か環境変数（`GIT_AUTHOR_NAME` / `GIT_AUTHOR_EMAIL` と `GIT_COMMITTER_NAME` / `GIT_COMMITTER_EMAIL`）のもの。どちらも無いときは、テストの前に止まる（`--dry-run` はコミットしないので確かめない）。メッセージはファイルのまま使われ、何も足されない。
   - コミットしても作業ツリーは変わらない（index.lua・生成ファイルは作業ツリーの状態のまま）。
5. メンテナーへの連絡（プルリクエストの説明など）に、コミットのハッシュ（スクリプトの最後に出る）・テスト数・ゲーム内で確かめるべきことを書く。

## 機能ファイルの形

`content/features/<name>.lua` は表を返します。`id` と `name` 以外はすべて任意。知らないフィールド（`gamescript` などの綴り間違い）は読み込み時にエラーになり、その機能だけ外されます。

```lua
local F = {}
F.id = "<name>"                                   -- ファイル名と同じ
F.name = { ja = "物価指数", en = "Price index" }  -- 設定画面のオン／オフの名前
F.description = { ja = "…", en = "…" }           -- そのツールチップ
F.defaultEnabled = true                           -- false なら初期値オフ
F.params = {                                      -- オン／オフの下に並ぶ設定
	{ key = "growth", name = { ja = "伸び", en = "Growth" }, tooltip = { ja = "…", en = "…" },
	  values = { { value = 0.01, ja = "1%", en = "1%" }, { value = 0.015, ja = "1.5%", en = "1.5%" } },
	  default = 2 },                                -- values の 1 始まりの番号。uiType は ComboBox（既定）か Button
}
F.strings = {                                     -- 設定以外の文（通知など）。strings.json に出る
	notice_title = { ja = "{1}年代", en = "The {1}s" },
}
F.modifiers = { loadModel = function(fileName, data, ctx) ... return data end }  -- 読み込み時
F.preRunFn = function(ctx, baseConfig, baseParams) ... end  -- 読み込み前。baseConfig（バニラの基本設定）はここでしか書けない。baseParams はバニラの設定（allModParams[""]）
F.postRunFn = function(ctx) ... end               -- 読み込み後（設定の書き換えはここ）
F.gameScript = {
	events = { "OnCalcTicketPrice" },               -- handleEvent が受けるイベント名（購読はコアが行う）
	stateVersion = 1,                               -- 保存する表の形を変えたら上げる
	init = function(ctx) return { ... } end,        -- 保存データが無いときの初期値
	migrate = function(old, oldVersion, ctx) return new end,  -- stateVersion が変わったとき（無ければ init）
	update = function(ctx, dt) ... end,
	handleEvent = function(ctx, src, id, name, param) return result end,
	onDisable = function(ctx) ... end,              -- オンからオフにされた後の最初の update で1回（セーブに残した値を戻す）
}
F.gui = {
	update = function(ctx) ... end,
	handleEvent = function(ctx, src, id, name, param) ... end,
}
return F
```

- `F.strings`: キー（英小文字・数字・`_`、`__` 不可）→ `{ ja, en }`。`luajit tools/generate.lua` が strings.json に `<接頭辞><id>__s__<キー>` で書く（mod.json には出ない）。使うときは `local text = require "hummer_age_of_mobility::/core/text.lua"` の `text.get(id, key, F.strings[key], lang)`: ゲームの `_()` で訳し、`_` が無い（ワーカー・テスト）か知らないキーなら渡した表から `lang`（ja / それ以外は en）で選ぶ。res ファイル（通知の種類など）では `_("<キー全体>")` を直に書き、テストでキーが `registry.stringKey(id, key)` と同じことを確かめる。
- `ctx.options`: `{ enabled = true, growth = 0.015 }`（選ばれた項目の `value`）。設定のキーは mod.json では `<name>`（オン／オフ）と `<name>__<key>` になる。
- `ctx.log`: `info(msg)`、`warn(msg)`、`over(label, value, limit, detail)`（`value > limit` のときだけ1行出して true）。行頭は `[AgeOfMobility] <name>: `。`over` は超えている間は毎回出るので、毎 tick 測る値なら state の印や月1回の集計と組み合わせる。
- `ctx.state`（ゲームスクリプトのみ）: `get()` はこの機能の保存データの写し（nil にならない。1回の呼び出しの中では同じ表）、`set(t)` で保存。**`set` を呼ばない変更は保存されない**（エンジンと同じ。他の機能が保存しても混ざらない）。保存できるのは表・文字列・数値・真偽値だけ。エンティティ id をキーにするなら `tostring` する。
- `ctx.state:broken()`（ゲームスクリプトのみ）: このワーカーでエンジンの state が読めなかったとき true。そのときの `get` は init の値で、`set` しても保存されない。「一度だけ送って、送ったことを state に記録する」もの（通知など）は先に確かめる（でないと、読めないワーカーで毎回送り直す）。読めないワーカーではコアが1回だけ `game state unreadable ...` と出す。
- `ctx.peek(id)`（ゲームスクリプトと GUI）: 別の機能の保存データの**写し**（変えても保存されない）。その機能が index に無い・まだ何も保存していない・stateVersion が古い形のまま・state が読めないときは nil。相手の init / migrate は呼ばない。相手がオフでも、保存済みのデータは読める。例: `ctx.peek("era_and_region")` を `era_and_region/region.lua` の `current` / `mix` / `blend` に渡す。
- `ctx.ring`（ゲームスクリプトと GUI）: AoM が財務に送った記帳の額を、財務の表の月の列 × 輸送手段 × 種類で覚える輪（`core/bill_ring.lua`、セーブの `core.ring`）。記帳を送ったら、送れたときだけ `require "hummer_age_of_mobility::/core/bill_ring.lua"` の `note(ctx, carrier, kind, amount)` を呼ぶ（額は記帳の符号のまま。`ctx.ring.add` を直に呼ばない）。`ctx.ring.read()` は輪の写しで、呼ぶたびに写すので GUI では間隔を空けて読む。中身と読み方は `docs/aom_stats_ingame.md`。
- `ctx.optionsOf(id)`（すべてのフック）: 別の機能の設定の写し（オフでも選ばれた値。index に無い id なら nil）。読み込み時に別の機能の設定に従うとき（vehicle_emissions が era_and_region の地域を読む）に使う。
- `ctx.configDict`（modifiers と postRunFn だけ。ほかは nil）: ゲームの config dict（climate・nameList など）を `{ キー = 文字列 }` にしたもの。ゲームが渡すのはペアの並び（`{{"nameList", ...}, ...}`）なので、core の `registry.configDictFrom` が直してから渡す。
- `ctx.isOn(id)`（すべてのフック）: 別の機能がオンなら true、オフなら false、index に無い id なら nil。`ctx.options` は自分の分だけなので、他の機能の状態を見せるとき（aom_window）に使う。
- `ctx.gameState`（GUI のみ、読み取り専用。保存データが無いか、stateVersion が古いままなら nil）、`ctx.guiState`（GUI のみ、`get` / `set`）。
- 複数の機能が同じイベントに答えたとき、表の同じキーの数値は**掛け合わされる**（運賃の倍率 `{ [0] = m }` を想定）。数値以外は先に答えた機能（index.lua の順）が勝つ。
- フックはすべて pcall の中で呼ばれる。modifier が失敗するか表以外を返すと、そのリソースはそのまま次へ渡り、機能ごと種類ごとに最初の1回だけログが出る。ゲームスクリプトのフックは1つの Lua 状態で5回失敗するとその状態では止まる。onDisable は成功するまで（5回まで）やり直される。
- コアの購読・オン／オフの確認は、ワーカーごとに最初の update と、その後 100 回に1回だけ（毎 tick state 全体を写さないため）。onDisable はオフにした後の最初の確認で呼ばれる。
- index.lua から行を消した機能は onDisable が呼ばれず、保存データもセーブに残る。外すときは先にオフにして1回遊んでから消す。

## 守ること（既知の落とし穴）

- **runFn から config_util や genericRep を呼ばない**。シミュレーションが固まった（2026-11-15）。設定の書き換えは `postRunFn` か `modifiers` で。
- generic な .res 設定を postRunFn で書き換えるときは `core/res.lua` を使う: `res.genericRep()`（無ければ nil）と `res.find(rep, 名前, 部分一致の文字列[, 種類])`（`find` で外れたら `getAllOfType` を userdata のまま読んで `getName` の部分一致。例外は「見つからない」扱い）。
- **モジュールローカルに状態を置かない**。update と handleEvent は呼ばれるたびに別のワーカーの Lua 状態で動く。続けて数える値・一度だけやることの印は必ず `ctx.state:get()` / `ctx.state:set()`。モジュールローカルは作り直してよいキャッシュだけ。
- **エンジンのリストは userdata のことが多い**。LuaJIT の `ipairs` / `pairs` は userdata を何も言わずに素通りする。`engine.vec(list)` でインデックス読みに直してから回す（`local engine = require "hummer_age_of_mobility::/core/engine.lua"`）。テストのモックも同じ振る舞いにしてあるので、`T.mock.userdata({...})` で確かめる。
- **`forEachEntityWithComponent` のコールバックの中でエンジンを呼ばない**。`engine.entitiesWith(kind)` で id を先に写し、そのあと処理する。LINE は回せないので `api.engine.system.lineSystem.getLines()`。
- 頻繁なイベント（運賃など）では `ctx.state:get()` を必要なときだけ呼ぶ（呼ぶたびに state 全体の写しが作られ、`set` すると書き戻しも起きる）。`ctx.state:broken()` と `ctx.peek()` も同じ（broken は state を読み、peek は呼ぶたびに相手の保存データを写す）。GUI の update は毎フレームなので、peek の結果を間隔を空けて読む。
- 「送って、送ったことを state に記録する」機能（感度・通知・経験値）は、`get` のあとに `ctx.state:broken()` を確かめて、true なら何もしない。
- デバッグログは閾値を超えたときだけ（`ctx.log.over`）。毎 tick・毎イベントの行は出さない。例外は月1行までの集計行（重さの比較用など、頼まれて出すもの。exposure_pollution_rating の `month N: ...`）。passenger_speed_xp は月の集計行に加えて、倍率が1を超えた町があり、その月に到着か送った経験値があるときだけ内訳の行（`month N bonus breakdown ...`）と、失敗したサンプルの LOG_BOOK（月3行まで）を出す。
- **機能ファイルのトップレベルで api を触らない**（`api.type...` などは関数の中で）。機能ファイルは runFn・ゲームのワーカー・GUI・テストのすべてで読まれ、api が無い場面もある。
- 保存データは小さく保つ。全機能の保存データは1つの表で、どれかの機能が `get` するたびにその機能の分が、`set` するたびに全体が写される。町ごと・車両ごとの大きな表は間引くか上限を決める。
- 時計: `os.clock` はプロセスの CPU 時間なので経過時間に使わない。ゲームスクリプトは `os.time`、GUI は `core/clock.lua`（`clock.now()` が `api.util.getApplicationTime` を読む。`api.gui.util` に時計は無い。周期は `clock.ticker`。gui.update・handleEvent など主スレッドから呼び、レシピの描画の中では呼ばない）、ゲーム内の時間は `engine.gameTime()`。
- GUI から自作のイベントを送るなら、名前に機能 id を前置きする（例 `"price_index.apply"`）。
- GUI スクリプトに聞くイベント（`api.gui.fireGuiScriptEvent`）の名前も、その機能の `gameScript.events` に入れる。ゲームスクリプトが購読した名前しか guiHandleEvent に届かず、答えが返らない（2026-11-28 E-20261128-10、誘致の町ウィンドウの帯が出なかった）。tests/core/project_test.lua が、送っている名前の全部が入っていることを確かめる。
- **GUI の画面（react）からゲームの API を呼ばない**。recipe の描画・`react.onStepTimer` は Main Pool のワーカーや react の後回しの段で走り、API は制限される（2026-11-15 外部の開発用の道具で落ちた、Dashboard Export では `fireGuiScriptEvent` が "API is currently restricted"）。画面が要る値は、react のイベント・クリックの中から `api.gui.fireGuiScriptEvent("hummer_age_of_mobility", "<id>.<名前>", param)` で聞き、機能の `F.gui.handleEvent` がメインスレッドで作って返す（戻り値がそのまま返る）。この名前は**ゲームスクリプト側で購読していないと guiHandleEvent に届かない**ので `F.gameScript.events` に載せる（handleEvent は自分の名前以外は nil を返す）。逆向きは `F.gui.update` から `api.gui.fireReactEvent(名前, param)` → recipe の `react.onEvent`。ゲームスクリプトへ記録を返すのは `api.cmd.sendCommand(api.cmd.makeScriptingSendEventCmd("", "hummer_age_of_mobility", "<id>.<名前>", param))`（`react.enqueueJoin` の中で）。見本は `features/aom_window/`（ボタンは `react-plugin ::MainModButtonAreaExtension` の res、画面の組み立ては builtin を引数に取る純粋な関数にしてテストする）。
- GUI の言語は `text.language()`（core/text.lua、"ja" / "en"）。
- Lua の書き方は既存に合わせる: タブのインデント、コメントは「なぜ」を英語で。
- **ゲームの Lua は PUC Lua 5.2.2**（LuaJIT ではない。本体のバイナリに `$LuaVersion: Lua 5.2.2`、`_VERSION` は `"Lua 5.2"`）。LuaJIT にあってゲームに無い関数は、テストでも消してある（下の「ゲームの Lua に合わせて消した関数」）。`math.log10` の代わりに `math.log(x, 10)`、`table.maxn` の代わりに `engine.maxn(t)`、`unpack` は `table.unpack`、`loadstring` / `setfenv` は `load(src, name, "t", env)` / `loadfile(path, "t", env)`。pcall の中で呼ぶと何も言わずに失敗するので、テストは content の全ファイルの字面も調べる（`tests/core/lua52_test.lua`）。

## テスト

- `luajit tests/run.lua` で全部走る（どのディレクトリからでも可）。`tests/core/*_test.lua` のあと `tests/features/*_test.lua` を名前順に読む。run.lua の編集は不要。
- テストファイルは `local T = ...` で始め、`T.test("名前", function() ... end)` を並べる。各ファイルの前にモジュールは読み直される。
- 使える道具（`tests/run.lua` / `tests/mock_api.lua`）:
  - `T.eq(a, b, msg)`、`T.near(a, b, eps, msg)`、`T.truthy(v, msg)`、`T.raises(fn)`
  - `T.feature("<name>")`: 機能ファイルをゲームと同じ検査つきで読む
  - `T.options({f}, raw)`: `raw = { ["<name>__<key>"] = 1始まりの番号 }` から ctx.options を作る
  - `T.gameScript({f}, w)`: その機能だけのゲームスクリプト（update / handleEvent / guiUpdate / guiHandleEvent）。呼ぶたびに「別のワーカー」になる（コアの側だけ。機能ファイルは同じ表のまま）
  - `T.worker("<name>" か {名前...}, w[, { modules = {パス...} }])`: 機能ファイルを読み直したうえでの `T.gameScript`。機能ファイルのモジュールローカル（ワーカーごとのキャッシュ）も新しくなる。補助モジュールは `modules` に書いたものだけ読み直す（テストが書き換えた補助モジュールはそのまま使われる）。戻り値は script と読み直した機能の一覧
  - `T.dispatch.installModifiers({f}, opts, addModifier)` と `w.applyModifiers(kind, fileName, data)`
  - `T.mock.world()`: `_G.api` / `_G.log` / `_G.addModifier` を入れた世界。`w.add(entity, "TYPE", comp)`、`w.modParams`、`w.gameTime`、`w.state`（エンジンの state、get/set は写し）、`w.logs` / `w.logsWith(s)`、`w.sent`。足りない api は自分のテストの中で `api.xxx = ...` と足す。
    共通で入っているもの（テストで値を置くフィールド）:
    - `api.engine.util.getYear` → `w.year`（既定 nil）、`api.engine.config.getConfigDict` → `w.configDict`（nil の間は例外）
    - `api.engine.util.town.isNeighbourTown` → `w.neighbours(a, b)` で隣にした組（両向き）
    - `ug_require` → `w.modules["/game_mechanics/towns/town_util.tl"] = {...}`（先頭の `::` は有っても無くても同じ。知らないパスは例外）。`w.required` に聞かれたパス（そのまま）
    - `api.type.enum.LandUseType` / `MoveMode`、`api.type.EmissionGrid.Type.Pollution`、`api.type.Vec2f.new`、`api.util.powerToDecibel`（0 で -inf）
    - 格子: `getInterpolatedEmission(pos, _, kind)` → `w.emissionAt(x, y, kind)`（既定 0）、回数は `w.gridCalls`
    - 建物の一覧: `getTown2BuildingMap()` → `w.townBuildings`（`[town] = { 建物... }`）、回数は `w.mapCalls`
    - `_G.ug_require` は world を作るたびに入る（前の world のものは残らない）。ug_require が無い場面を試すときは、テストの中で `_G.ug_require = nil` にする
  - `T.mock.userdata({...})`: エンジンのリストの代わり（`#` と `[i]` は効き、ipairs / pairs は何も返さない）
  - `w.genericRep({ {name, data[, type]}, ... }, { noFind = true })`: `api.res.genericRep` を入れて返す（`T.mock.genericRep` は入れずに返すだけ）。id は並びの番号、`get` はデータの写しを返し `setData` だけが保存する、`getAllOfType` は userdata、`noFind` で `find` が常に外れる（`getName` の走査だけで見つかる）。確かめる用に `rep.sets`・`rep.data(id)`・`rep.written[name]`
  - `T.mock.useFn("hummer_age_of_mobility::/x.script@fn")`: util.useFn と同じく `content/x.script.lua` の `data()[fn]` を返す（この MOD のファイルだけ）
- ゲームの Lua に合わせて消した関数（`tests/lua52.lua`、テストの前に nil にする）:
  - 5.1 の名残で 5.2.2 に無い、または互換用でその関数名の文字列がゲームのバイナリに無いもの: `math.mod`、`table.maxn`、`table.getn`、`table.setn`、`table.foreach`、`table.foreachi`、`string.gfind`、`loadstring`、`setfenv`、`getfenv`、`debug.setfenv`、`debug.getfenv`、`gcinfo`、`newproxy`
  - ゲームのログで nil と分かったもの: `math.log10`（2026-11-15。名前の文字列は別の用途でバイナリにある）
  - 5.3 の関数で LuaJIT 2.1 にあるもの: `table.move`、`coroutine.isyieldable`
  - LuaJIT だけのもの: `jit`、`bit`、`require "ffi"` / `"bit"` / `"jit.*"` / `"table.new"` / `"table.clear"` / `"string.buffer"`
  - 合わせているのは関数の有無だけ（5.2 の `__pairs` / `__ipairs` / 表の `__len` などの振る舞いの違いは再現しない）。`math.pow` / `math.atan2` / `math.ldexp` などは 5.2 にあるので残す。
  - 消していない（ゲームにあるか確かめられない）: グローバルの `unpack`（`table.unpack` を使う）、`module` / `package.seeall` / `package.loaders`（名前はバイナリにある）。逆にゲームにあって LuaJIT に無い `bit32` はテストでは使えない。
  - テストファイルと `tests/mock_api.lua` は、モックを作るために `newproxy` / `setfenv` / `getfenv` / `loadstring` をそのまま使える（自分の環境に入れてある。`_G` には無い）。機能のコードからは見えない。
- 入れるテスト: 代表ケースと、エッジケース（nil・空・userdata のリスト・オフのとき・別ワーカーでの state の引き継ぎ・stateVersion の変更）。バグ修正なら再現条件の回帰テスト。
- `index.lua` に載った機能には `tests/features/<name>_test.lua` が必須（無いとテストが落ちる）。生成ファイル（mod.json / strings.json / ビルド id / _metadata/modinfo.json）が今のファイルと合わなくてもテストが落ちる（`luajit tools/generate.lua` で直る。ビルド id は content の全 Lua ファイルのハッシュなので、作業ツリーではほかの機能の作業でもずれる。コミット時はスクリプトが自動で生成する）。

## メンテナー向け

- 古いコードの検出はビルド id（content の Lua ファイルのハッシュ、`tools/generate.lua` が `content/core/build.lua` と `content/mod.script.lua` の `BUILD` 行に書く）で自動。ゲームは1回の起動中、最初に読んだコア・index・機能ファイルを持ち続けるので、更新後に再起動しないと `[AgeOfMobility] core is from before the last update (build xxxx (want yyyy)) ...` と出て何も適用しない。
- `content/core/core.lua` の `VERSION` は公開版の番号。手で上げる（検出には使わない）。
- 読み込み時のログ: `[AgeOfMobility] running vN (build xxxxxxxx): <id>=on/off ...`。これは runFn を走らせた **その Lua 状態** の結果で、ロード後に作られる状態（Sim Pool・Main Thread など）は新しいコアで動くので、ロード本体（Load Game Pool）が古いコアで何も当てなかったときも `=on` と出る（2026-11-15、12か月の確認が無駄になった）。
- 読み込み時の機能（modifiers・postRunFn）が当たったかは、ゲームスクリプトの `[AgeOfMobility] game running vN (build xxxxxxxx): load-time: applied at postRunFn; <id>=on/off ...`（ロードごとに1行）と GUI の `[AgeOfMobility] GUI running vN (build xxxxxxxx), load-time: ...` で確かめる。`load-time: SKIPPED ...` ならゲームを再起動する（そのときは GUI から通知「ゲームを再起動してください」が1回出る）。`unknown (...)` は印が読めなかったとき。分かるのは postRunFn を走らせた Lua 状態の結果だけ（別の状態で走る modifier だけが古い、という混在は見えない。2026-11-15 の事例はロードの状態がすべて古かった）。
  - 仕組み: mod.script の postRunFn が結果（`status` = applied / stale、`build`、`core`、postRunFn の失敗数、ロードごとの `stamp`）を `content/core/aom_load_marker.res`（generic な game_script_config）に `setData` で書き、`core/load_marker.lua` が読む。ワーカーと GUI は別の Lua 状態なのでグローバルの印は届かず、セーブの state はロードを越えて残るので使わない（generic な res はロードごとにファイルから読み直される）。書く側は mod.script.lua の中にある（古いコアのときこそ書く必要があり、コアのモジュールは古いか無いかもしれない）。runFn からは書かない（genericRep で固まった）。
  - 1行だけにする印は、エンジンの state の `core.loadSeen`（そのロードの stamp、印が無ければ `"unknown"`）とワーカーごとの `lastStamp`。報告を済ませたワーカーは60秒に1回しか印を読み直さない（bookkeeping は100 update ごと）。通知は GUI の最初の guiUpdate から送る（GUI の Lua 状態はロードごとに1つ）。通知の種類は `content/core/restart_notice.res.lua` / `.script.lua`（文はコアの中に ja / en。strings.json には出ない）。
  - 判定は `load_marker.verdict(marker, そのLua状態の core.BUILD)`: `stale` か、ロードのビルドがこの状態のビルドと違えば SKIPPED。
- ゲームで試す前に、作業ツリーを HEAD に揃える（コントリビューターの作業中の行や生成ファイルを外す）: 全員のコミットが済んでから `git checkout HEAD -- content/features/index.lua mod.json strings.json content/core/build.lua content/mod.script.lua`。作業中のファイルが残っていても、index に載っていなければ読み込まれない。
- 機能の順番を変えるときは index.lua の行を並べ替え、`luajit tools/generate.lua`。
- 別の作業ツリー（`git worktree`）で作ったブランチを合わせる場合、`.gitattributes` で index.lua は `merge=union`（両方の行が残る）。mod.json / strings.json の衝突は `luajit tools/generate.lua` で作り直して解消する。

## 公開（メンテナー）

0. `content/core/development.lua` を `return false` にする（作りかけの機能を止める）。`true` のままでは 2 と 3 が止まる。公開のあと `true` に戻す。手順は `docs/release.md` の「開発版と公開版の切り替え」。
1. `tools/generate.lua` の `M.META.revision` を上げ（mod.io の更新ごと）、`luajit tools/generate.lua`、テストを通してコミット。
2. `python3 tools/package.py` で `dist/hummer_age_of_mobility_1.zip`（mod.json・strings.json・content/・_metadata/ と、LICENSE を LICENSE.txt として。ゲームの検証が拡張子なしのファイルを拒むので、名前に .txt を付ける）。
3. `python3 tools/stage.py` で `local/staging_area/hummer_age_of_mobility_1` を作り直す（初回だけ `--first-upload`。2回目以降はゲームが書いた `_metadata/mod.io_fileid.txt` を残す）。ゲーム内で MODハブ > マイMOD > 再検証 > 更新。
4. mod.io のページの文は `docs/modio_description.md`。
5. 地域ごとの数値の今: 期待速度には地域差が入っている（`passenger_speed_xp/expected_speed.lua` の表。違うのは上がる時期だけで、北米・欧州・日本の順に上がり、1990年代までにどの地域も同じ値）。運賃と産業の公害の数値の地域差はまだ無く、どの地域も同じ値。例外は3つ。車両の公害（vehicle_emissions）: 道路の内燃機関の排ガスの段階が北米・日本は欧州より10年早い。住民の公害の感度（exposure_pollution_rating の表）: 1900年は現代の水準の25%で、欧州は2010年代、北米・日本は2000年代に現代の水準（バニラ）に届く。公共交通への補助（transit_subsidy）: 欧州は1960年代から1980年代に40%、北米は1970年代から20%、日本は同5%。値は読み込み時に決まるので、地域は era_and_region と同じ規則（`region.atLoad`: その設定、自動なら runFn の config dict の nameList）で読み込み時に決める（セーブの記録とずれるとログに警告）。特急料金（express_fare）の基準は期待速度と別の年代の表（`express_fare/model.lua` DECADES、D-20261201-12）で、どの地域も同じ値。時代紹介の実行時の行（車両の排出規制・公害の感度・公害対策・期待速度・特急料金の基準・公共交通への補助・インフレの設定（セーブの最初の時代紹介だけ）、この順）は `texts.runtimeLines(region, decade, show)` で、どれを出すかは名前つきの表 `show = { speeds, emissions, sensitivity, controls, express, subsidy, inflation }` で渡す（位置引数にしない。各ブランチが第4引数を別の意味で足して食い違ったため）。時代紹介の文は欧州・北米・日本のそれぞれにある（`era_and_region/texts.lua`。北米・日本の車両の行は欧州と同じバニラの一覧で、地域の話の注記だけが違う。ある地域に無い回は欧州の文を借りて注記を出す。今は3地域とも1900〜2030年代の14回（ゲームの終わりを2035年と想定）がそろっているので、借りるのは知らない地域のときだけ）。物価指数・公害の係数・低公害型のメンテナンス設備にも地域差は無い。地域差を足したら、`M.META` と `docs/modio_description.md`（ja / en）の文化圏の説明（「欧州・北米・日本（文化圏）」の段落、時代紹介の段落）をその状態に合わせて直す。
