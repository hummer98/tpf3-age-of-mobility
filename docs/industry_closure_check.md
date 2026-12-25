# 産業の閉鎖と誘致（industry_closure）・産業の取引実績（trade_record）: ゲーム内での確かめ方

機能:
- industry_closure: 産業の窓に「¥x で閉鎖」、建設メニューのパーク（トロフィー）に誘致の項目（産業ごとの項目 → 地図で町をクリック → 確認のダイアログ）を足す。原料の産業（受け取る貨物の無い産業）はバニラの「資源調査」のタブ、加工の産業は「産業の誘致」のタブ（D-20261119-07）。閉鎖はお金だけですぐ。誘致は申し込みで払い、30〜45 日後に町の外れに建つか、建たなければ全額を返す（D-20261128-07）。結果は通知で出る。
  - 閉鎖の費用 = 閉鎖の基準額（既定 2,000,000、1900年の額）× 産業のレベル × 物価指数。
  - 誘致の費用 = 閉鎖の基準額 × 誘致の割合（既定 1/4）× 物価指数 → 既定で 500,000 × 物価指数。
  - 物価指数は price_index がオンのとき 1.015^(年 − 1900)（1950年 ≈ 2.11、1980年 ≈ 3.29）、オフなら 1。
- trade_record: 毎月1回、全産業の「生産の評価 × min(1, 出荷量 ÷ 生産量)」（バニラの自動拡張の評価と同じ式）を読み、
  閾値（既定 0.5）以上の月を直近 12 か月で数えて state に持つ。ゲームの動きは何も変えない（増産の門の前提）。

## 仕組み（確かめるときに知っておくこと）

- 閉鎖のカードと誘致の道具は GUI スクリプトに見積もりを聞き（fireGuiScriptEvent: `industry_closure.quote_close` / `industry_closure.quote_tool`）、確定でゲームスクリプトへ依頼を送る
  （`industry_closure.close` / `industry_closure.attract`）。ゲームスクリプトは handleEvent で列に積むだけで、
  update が1件ずつ処理する（コールバックなし、ビルドの pre/post の間は送らない）。
- 閉鎖: 送る直前に所持金を確かめ、`createProposalRemove` → `makeWorldBuildProposalCmd(p, ctx, true, false, true)`
  （バニラの閉鎖と同じ）。次の look（約1秒後）で構造物が消えていれば、そこで請求（JournalEntry、種類 OTHER）し、
  先に読んでおいた行き止まりの道路（`findSegmentsToDelete`）を取り除く。30秒たっても残っていれば請求しない。
- 誘致: 申し込みで払い、30〜45 日（ゲームの日）待つ。そのあと1日に1回 `makeIndustrySpawnProposal(種類, 町)` を引き、帯（どの町の建物からも 400 m 以上、ほかのどの町の建物よりもその町の建物に近い。2巡目は外側なし。D-20261211-07）に入った案だけを
  `makeWorldBuildProposalCmd(p, nil, false, false)` で建てる。送ってからゲームの2日で産業が増えなければ断られたと数え、次を引く。2巡で建たなければ全額を返す（job.lua）。
- ログの接頭辞は `[AgeOfMobility] industry_closure:` と `[AgeOfMobility] trade_record:`。時刻は UTC。

## 手順

1. ゲームを再起動する（ビルド id が変わるので必須。新しいファイルを足したので必ず再起動）。
   `[AgeOfMobility] game running ... industry_closure=on ... trade_record=on` を確かめる。

### A. 閉鎖の費用が請求されるか
2. 1900年ごろのセーブで、町の近くの（プレイヤーのものでない）産業の窓を開く。「在庫の増強」のカード（公害対策・増産のカードの下、アップグレードの最後のカード）の下・在庫の下・グラフの上に見出し「閉鎖」＋AoM の札、その下にバニラのカード（地・枠・角丸）、
   「買い取って取り壊します。…」と主ボタン「2,000,000 で閉鎖」が出ること（price_index がオンで1900年なら 2,000,000 × レベル）。
   - 出ないとき: カードの描画か見積もりが失敗している。ログの `industry_closure: ... failed` を探す。
     特に `industry_closure: industry_closure.quote_close failed: ... API is currently restricted` が出ていれば、
     窓を開いたとき（onMount）に GUI スクリプトへ聞く形が産業の窓では使えない（クリックで聞く形に直す）。
3. 所持金を確かめてから押し、確認の文「「<産業名>」を閉鎖します。元に戻せません。」と「… で閉鎖」「やめる」が出たら「… で閉鎖」。
   - 数秒で産業が消え、所持金が費用ぶん減る。財務の表で「その他」の行に費用が載る。
   - ログ: `closed <産業名> (industry N, <種類>, level L): billed 2,000,000 (2,000,000 x level L x price index 1.000), balance before ..., road pieces cleared a of b`
   - **確かめる: 取り壊しそのもので別の費用（取り壊し費など）が引かれていないか**（playerInitiated=false なので引かれないはず。
     引かれていれば二重払いなので、所持金の減りが費用と一致するかを見る）。
   - **確かめる: ログの level の値**（1 から始まるのか 0 から始まるのか。0 なら費用は level 1 と同じ扱い）。
   - 取り壊しの proposal に産業の構造物以外（つながったプレイヤーの道路など）が入っていると送らない。
     そのときのログは `the removal would take more than the industry's own construction`（請求なし）。どの産業で出たかを記録する。
   - 閉じた種類（placementTag）を、バニラの閉鎖と同じに 0.5〜1 年、出現の候補から外す（C を参照）。日誌の `industry_closed_<種類>` は送らない（本体 40459 は書かず、読みもしない）。
4. 所持金が費用より少ない状態で窓を開くと、黄色（バニラの警告の色）の「所持金が足りません。」の下に、灰色の押せない「… で閉鎖」が出ること。
5. 「結果を見る」で「閉鎖しました（… を支払い）」と出ること（窓が閉じていれば、別の産業で試す）。長い文（`close_lead`）で産業の窓が横に広がらず、バニラのカードの中で折り返すことも見る（ContentCard の中の TextView の規則に任せている）。

### B. 道路が残るか
6. 閉鎖した産業の場所を見る。産業の取り付け道路（行き止まりになる部分）が消え、町の道路・プレイヤーの道路は残ること。
   ログの `road pieces cleared a of b` の a と b（b = バニラが消す候補の数、a = 実際に消した数）を記録する。
   - 道路が残っていたら、b が 0 か（候補なし）、a が 0 か（送る前に消えた／失敗）を見る。

### C. 閉じた種類を出さない（D-20261211-02 (2)、本体 build 40459）
- 仕組み: 本体 40459 は、自分で閉じた産業の placementTag を、バニラの産業のゲームスクリプト（`::/game_mechanics/industries/industries.gs`）の state の `forbiddenTags`（`{ { tag, untilTick }, ... }`、untilTick の小さい順）に入れ、その tick まで出現の候補から外す（industry_spawn_util.tl の forbidTagAfterClosure・getForbiddenTags）。長さは 0.5〜1 年の乱数を、`ceil(年 × getDefaultYearDuration() ÷ (1000 × dt))` で tick（GAME_TIME の updateCount）に直したもの。
- AoM の閉鎖も、閉鎖が済んだ（構造物が消えたのを見た）ときに、同じ形・同じ長さで、その一覧に書く（`industry_closure/forbid.lua`）。書き方は GAME_SCRIPT の component の `state_native:insert("forbiddenTags", 新しい一覧)`（一覧ごと書く）。次の tick 以降に読み直し、無ければ書き直す（5 回まで）。ポーズ中（dt 0）は、動き出した最初の update で書く。
- 誘致はこの一覧を見ないので、外している間も申し込める。
- ログ: 読み直せたら `closed <種類> kept from spawning until tick N (Y years), read back from ::/game_mechanics/industries/industries.gs`。書けなかったら（WARN）`closed <種類>: could not keep it from spawning (5 writes to ... not read back)`。

外から読む口（ゲームを変えない。ゲームスクリプトの側の Lua で次の式を評価する）:
- AoM が外した種類と期限（直近 10 件。状態の `f.industry_closure.forbid`）:
  ```lua
  return api.engine.getComponent(api.engine.system.gameScriptSystem.getEntityForGameScript("hummer_age_of_mobility::/age_of_mobility.gs"), api.type.ComponentType.GAME_SCRIPT).state.f.industry_closure.forbid
  ```
  1 件の欄: `tag`（placementTag）、`at`（閉鎖が済んだゲーム時刻 ms）、`years`（引いた長さ、0.5〜1）、`status`（`pending` まだ書いていない／`written` 書いて読み直し待ち／`confirmed` 読み直せた／`failed` あきらめた）、`tries`（書いた回数）、`tick`（書いたときの updateCount）、`dt`、`untilTick`（この tick まで外す）、`wroteTick`（最後に書いた tick）、`err`（書けなかった理由）。
- バニラの一覧と今の tick（いま外れているのは `untilTick > tick` のもの）:
  ```lua
  local c = api.engine.getComponent(api.engine.system.gameScriptSystem.getEntityForGameScript("::/game_mechanics/industries/industries.gs"), api.type.ComponentType.GAME_SCRIPT); return { tick = api.engine.getComponent(api.engine.util.getWorld(), api.type.ComponentType.GAME_TIME).updateCount, forbiddenTags = c.state.forbiddenTags }
  ```

7. 1 つしかない種類の産業（その物資の供給元がこれ 1 つだけのもの）を閉鎖する。上の 2 つを読み、AoM の記録が `confirmed`、バニラの一覧に同じ `tag` と `untilTick` があることを見る。
8. 1 年進める。`untilTick` を過ぎるまで同じ種類が出ないこと（地図の産業の数、ログの `Spawned industry`）。過ぎたあとは、需要があれば出てよい。
9. 外している間に、同じ種類を誘致で申し込めること（D の手順）。

### D. 誘致（建設メニューのパーク、D-20261128-07）
e2e はクリックを送らないので、ダイアログは試験用のイベントで開いて押す（`--param hummer_age_of_mobility:dev_tests=2` で読み込んだときだけ効く）:
- `event industry_closure.attract_dialog '{"town":<町の id>,"tag":"<種類の placementTag>"}'`: 町をクリックしたのと同じダイアログを開く。ログ `industry_closure: test dialog shown for <tag> near <町の id>: can attract`（押せないときは `greyed: <理由> / …`。本文の上の赤い行と同じ文・同じ順）。
- `event industry_closure.attract_confirm`: 「… で誘致」を押す。ログ `test confirm sent`（押せないとき・開いていないとき `refused`）。
- `event industry_closure.attract_skip '{"wait":true}'`（待ちを飛ばす）・`'{"gate":true}'`（次の誘致の 5 年を過ぎたことにする）。AoM のボタンがゲームスクリプトへ渡す（script-event でも同じ）。ログ `attract: test skip wait` / `gate`。

8. 建設メニューのパーク（トロフィー）を開く。タブが ランドマーク・**資源調査**・**産業の誘致**・機械工 の順に並び、項目の説明が「町の外れに<産業>を誘致します。」と、受け取る貨物 → 出す貨物の2行だけであること（待ちと「請求しません」の行は無い）。
9. 項目を選ぶと、地図に町の境界が出て、カーソルがバニラの資源調査のものになること。町の外では白で「産業を誘致する町を選択」だけ。町の上では、押せる町は緑で町の名前だけ、押せない町は町の名前と理由が1行ずつ赤。
10. 町をクリック（e2e では attract_dialog）: バニラの確認のダイアログ（ゲームの終了の確認と同じ形）が、画面の中央に1つ出ること。`frame` で見る: 題「産業の誘致」、本文「<町> に<産業>を誘致します。30〜45 日ほどで、町の外れに建ちます。建たなかったときは、費用を返します。」、青い主ボタン「<費用> で誘致」、灰の「やめる」。押せない町（例: 所持金が足りない）では、本文の上に理由が1行に1つ、地図のツールチップと同じ赤い帯で全部出て、本文は押せる町と同じ、主ボタンは灰で押せないこと（D-20261218-26）。字の大きさ（中・大）、英と日で欠けないこと。別の町をクリックすると、中身がその町に替わること。「やめる」・Esc で閉じ、道具は残ること。
11. 「… で誘致」（e2e では attract_confirm）: ダイアログが閉じ、道具から出ること。ログ `attract <種類> near <町> (town N): paid …`、所持金がその場で減ること。
    - その町の町ウィンドウの上（補助金の紫の知らせの下）に、紫の帯「誘致中: <産業>」が1本出ること。ほかの町には出ないこと。バニラの知らせの欄と同じ色・枠に見えるか（違えば town_banner.css.lua の値を直す）。
    - 誘致中は、パークの誘致の項目が全部灰色になり、理由「誘致中: <町> の<産業>」が出ること（数秒以内）。
12. 30〜45 日後（e2e では attract_skip wait のあと、1日ほど進める）: 1日に1回、案を引き、帯の中だけを建てる。ログ（1巡ごとに1行）`round 1: drawn N, none N, position unread N, near N, nearer another town N, in the band N, refused N`。建ったら `attracted <種類> near <町> …: round …, built X days after it was sent`。この X で job.lua の BUILD_DAYS（2日）が足りているかを決める。
    - 建ったとき: 通知「誘致した<産業>が <町> に建ちました。」、帯が消えること。通知を押すと新しい産業へカメラが動くこと。建った場所が、どの町の建物からも 400 m 以上、ほかのどの町の建物よりもその町の建物に近いこと（1巡目のとき）。
    - 建たなかったとき（2巡のあと）: 通知の題「誘致できませんでした」、本文に「<町> の<産業>」の1行（理由が「土地がありませんでした」のときは、理由の文に町と産業が入っているので出ない）、理由の1行（多かった落ち方）、「費用 … を返しました。」「次の誘致は、すぐに申し込めます。」。所持金が戻ること。ログ `nothing built (most draws: …), refunded …`。帯が消えること。
13. stdout.txt に `ERROR` と `Step() failed` が 0。

### D1. 需要か使い道がある種類だけ（D-20261119-10）
- a. 1900年代の新しいゲーム（または今のセーブ）で、パークの「資源調査」と「産業の誘致」のタブを開く。マップに無く、産物を町が求めておらず、マップの産業も原料として使っていない種類（例: 温帯の始めの車両工場・機械工場・工具工場）は、項目が一覧に残ったまま灰色になり、押しても道具が始まらないこと。項目にマウスを乗せると、絵の左下に「まだ <品目> の需要がありません」が出ること。
- b. もうマップにある種類、産物を町が求めている種類（町の窓の需要）、マップの産業が原料として使う種類（例: 製材所があるなら伐採場）は、押せること。2つのタブとも同じ決まりであること。
- c. 町の窓の需要に出ている品目（例: 1909年のセーブの れんが・衣類・魚・燃料・肉・板材・野菜）を作る種類が押せること（町の需要の番号と産業の貨物の番号が合っているかの確かめ。全部灰色や全部押せるなら番号がずれている）。いちご農園は誘致の一覧にもともと出ない（置き方の決まりが別）ので対象外。
- d. 判定は暦の月に1回: 町に新しい需要が出た月の翌月の頭までに、その産物の種類が押せるようになること（月の途中ではそのまま）。ゲームを止めている間は変わらない。重さ: 性能計測（perf_meter）がオンなら `industry_closure` の `demand_scan` が月に数回（GUI の読み込み1回＋月替わりごと）だけ数えられ、1回が数 ms 以内であること。
- e. 灰色の項目は、地図の道具からも誘致できないこと（町の上で同じ赤の理由「まだ <品目> の需要がありません」が出て、ダイアログの「… で誘致」が灰色で押せない）。項目が灰色にならない場合（メニューが定義を写していたとき）でも、ここで止まること。
- f. 古いセーブ（この変更の前）を読んでも、誘致の state はそのままで、判定はその場で読み直されること。

### D2. 次の誘致の条件
- 誘致した産業が建ってから 5 年（既定のカレンダーの速さで 7,305,000 ms）たつか、その産業から生産能力の 4 年分（設定「次の誘致に要る運び出し」2〜5）を運び出すと、次を誘致できる。マップ全体で1つ。1つ目は条件なし。
- a. 1つ誘致して建てる。町の上とパークの項目に、赤の「次の誘致まで: <町> の<産業>から あと N 個、または <日付>」が出ること。N が月に1回減ること（路線を引いて運び出す）。
- b. 運び出しが足りたら、日付の前でも押せるようになること。e2e では attract_skip gate で 5 年を過ぎたことにする。
- c. 建たなかった（返金した）誘致は、条件を変えない。直前に誘致した産業を閉鎖すると、次の月から条件が無くなること（ログ `the last attracted … is gone, the next attraction is free`）。
- d. 閉鎖には待ちが無いこと。

### D3. バニラの資源調査を無効化（prospecting_off）
- 仕組み: postRunFn が company_exploration（バニラの資源調査の 12 項目）の `requiredTags` と `menuCategory` を外す。
  資源調査の項目は requiredTags のある exploration からしか作られず（construction_react_util getPerksProspectionDefinitions）、
  会社のランクの報酬の一覧も同じ定義から作られる（getAllCompanyDefinitions はメニューの有無を見ない）ので、どちらからも消える。
- a. 再起動後のログに `[AgeOfMobility] prospecting_off: 12 of 12 prospections taken out of the build menu and the rank rewards` があること（Lua 状態ごとに1回ずつ）。
- b. 新しいゲーム: パークの「資源調査」のタブにバニラの「資源を調査します： …」が無いこと。会社の窓のランクの報酬（ランク 1〜9 あたり）に資源調査が無いこと。
- c. 古いセーブ（AoM の「資源調査を何度でも」がオンで、資源調査を始めて6か月たっていないもの）を読む: 落ちない・赤い表示が出ないこと。
  - ログに `[AgeOfMobility] retired prospection_cooldown: N bills not sent dropped` が1回だけ出ること（N はふつう 0）。
  - 進行中の資源調査は、バニラの確率（毎月 20%→60%）で続き、見つかればバニラの通知が出る、6か月で見つからなければ「見つかりませんでした」の通知が出ること。どちらでも所持金は減らない（費用は始めたときに払い済み）。
  - 会社の窓や資源調査のタブに、古い資源調査の残り（鍵・クールダウンの表示）が出ないこと。
- c2. 「資源調査」のタブでヘルプ（？）を開く: バニラのヘルプ（HELP_CONSTRUCTION_PERKS_PROSPECTION、6か月の資源調査の説明）がそのまま出るかを見て記録する（タブをそのまま使っているので、AoM からは変えていない。既知の制限）。
- c3. 「産業の閉鎖と誘致」をオフにして再起動: 「資源調査」のタブも「産業の誘致」のタブも出ないこと（原料の産業は、バニラが自然に出すものだけになる）。
- d. 「バニラの資源調査を無効化」をオフにして再起動: バニラの資源調査の項目が「資源調査」のタブに戻り、原料の誘致の項目と並ぶこと。

### E. 取引実績が線を止めると何か月で下がるか
14. 月が変わるたびに1行: `trade_record: month N: industries 120, rated 110 (no output 10, failed 0), at or above 0.50 25, on record 30 (was 29), with 6+ of 12 months 12`。
    `failed` が 0 でなければ、その下の `industries failed` の行のエラーを記録する。
15. よく運んでいる産業（出荷の多い炭鉱など）を1つ決め、その産業の id（閉鎖のカードのログや窓から）を控える。
    12 か月以上運んだあと、その産業から運ぶ路線を止める（車両を止める・路線を消す）。
    - 毎月の行の `at or above` が減る月と、その産業の実績がいつ閾値を下回るかを見る。
      「per year」の値が直近12か月の移動窓なら、止めてから数か月は評価が残る（すぐ 0 にはならない）。
      止めた翌月にすぐ下がるなら、per year は「今の速さを1年に換算した値」。
    - 確かめ方: AoM ウィンドウでは出ないので、セーブの state（`trade_record` の `ind["<id>"]` の "1"/"0" の並び）か、
      毎月の行の数の変化で見る。何か月で `0` の月が始まったかを記録する。
16. 閉鎖した産業の id が誘致などで別の産業に使い回されても、構造物の建った時刻（timeBuilt）が違えば実績は引き継がない。
    閉鎖のすぐあとに誘致した産業が、翌月の行で `on record` に古い月数つきで入っていないかを見る。

## ほかの機能から取引の実績を使うとき

- `require "hummer_age_of_mobility::/features/trade_record/record.lua"` の
  `record.hasRecord(ctx.peek("trade_record"), industry, minMonths)` / `record.months(...)` を使う。peek が nil（trade_record が一度も走っていない）なら実績なし。
