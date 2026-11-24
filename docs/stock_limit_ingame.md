# 産業の在庫の欄の上限（stock_test）ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'stock_test' stdout.txt` で、この試験の行がすべて出る。

決定: D-20261117-54。`recipe.lua` の `M.MAX_STOCKS = 10` は仮の値。バニラの industryutil は自分の産業に 5 を assert するが（`assert(#stocks <= maxStocks)`、元のスクリプトの在庫だけ）、エンジンがいくつまで受け付けるかは分からない。アップグレードの段7は4欄の産業（製鉄所・石油精製所・食品工場・自動車工場）を 10 欄より多くする。そこで、4欄の産業を 12・14・16 欄にして、次の5つを確かめる。

1. ゲームが落ちない
2. 建て替えが通る
3. 産業の窓が崩れない
4. 品目を届けると規則が消費して効く
5. セーブして読み込み直しても残る

通れば、確かめた数まで `MAX_STOCKS` を上げる。

## 仕組み（何が起きるか）
- AoM の設定「開発用の試験の機能」（`dev_tests`、初期値はオフ）がオンのときだけ受け付ける。オフなら `[AgeOfMobility] dev_tests: industry_upgrades.stock_test ignored: the development test tools are off (mod setting dev_tests)` が1行だけ出て、何もしない。リモート操作ツールでは `--param hummer_age_of_mobility:dev_tests=2` で読み込む。`reset` も試験のイベントなので、試験で建て替えた産業を元に戻すのは、オンにしたまま `reset` を送ってから（オフにしてからでは戻せない）。
- 試験のイベント `industry_upgrades.stock_test` は react のイベント。リモート操作ツールの `event` で送る。**その産業の窓が開いているときだけ**、窓のカード（card.script.lua）がゲームスクリプトにコマンドで渡す（窓が開いていなければ何も起きず、ログも出ない）。
- ゲームスクリプトは、本物のアップグレードと同じ経路で建て替える（`world.rebuild` → `createProposalReplaceConstruction`。今のアップグレードの段は保つ）。違うのは、construction の params に試験の値を足すことだけ:
  - `hummer_aom_stock_test`: 欄の合計（0 = 試験なし）
  - `hummer_aom_stock_test_cargo`: 品目の候補（resource 名を `;` でつないだもの）
  - `hummer_aom_stock_test_one`: 規則を1つにまとめるか（1）、欄ごとに1つか（0）
  - `hummer_aom_stock_test_run`: どの依頼で建てたかの印（建て替えが通ったかを見分けるため）
- 建て替えのとき、包んだ updateFn（wrap.run）が、アップグレードの欄と規則を足した後で、足りない分の入力の欄とブースターの規則を足す。**MAX_STOCKS の判定はこの試験だけ外す**。ふだんのアップグレードの判定は今のまま（試験の欄を数えずに、産業の欄とアップグレードの欄で判定）。
- 足す品目は、その産業がまだ持たない、AoM の全気候の8品目（鉄鋼・機械部品・ガラス・化学品・鋼板・プラスチック・工具・板材の順）から先に取る。足りなければ、マップのどこかの産業が作っている貨物（旅客以外、CargoTypeId の順）から、同じ品目を重ねずに取る。それでも足りなければ、取れた分だけ足す（ログに `SHORT`）。
- 規則: 既定は**欄ごとに1つのブースター**（1周期に1つ、年4回。在庫の上限 8）。1品目を届ければその規則が動く。`"one": true` なら、アップグレードと同じく全部を1つの規則にまとめる（入力は AND なので全品目が要る）。
- 試験のブースターの boostFactor は **0.0573**（産業の窓のブースターの行で +5.73%）。公害対策（0.01〜0.05）、増産（印 0.00137）、Industry Upgrades の注文（0.01 未満）、バニラ（0.5 以上）のどれとも違うので見分けられる。AoM のほかの部分からは「AoM のものでないブースター」に見える（動くとバニラの公害の段階が1つ上がり、公害対策の係数はそれを戻さない）。
- 試験の値は params に残るので、その後のアップグレードの建て替えでも試験の欄は残る。外すには reset を送る。
- 試験の依頼はセーブの AoM のデータ（industry_upgrades の slice の `stockTest`）に1つだけ持つ。建て替えが 60 秒で見えなければあきらめる。

## 準備
- テスト用のセーブを使う（本番のセーブではしない。建て替えと試験の欄は戻せるが、落ちたときに困らないように）。
- AoM の「産業のアップグレード」がオン（既定）。産業が包まれていること（読み込み時に `industry_upgrades: wrapped ...` の行）。
- リモート操作ツール（ゲームの外から速度・読み込み・窓・react のイベントを操作するもの）。ゲームを使うのは他の作業と調整してから。以下、そのコマンド（所有者の名前の指定を含む）を `$RT` と書く:

```
RT="<リモート操作ツールのコマンド> --owner <名前>"
```

  `window` と `event` は速度のボタンが画面にあるときだけ通る。

## 産業の選び方
- もともと4欄の産業: **自動車工場**（タイヤ・鋼板・機械部品 → 自動車。本命: 「4 stocks + 5」はここ）、製鉄所、石油精製所、食品工場。
- 自動車工場なら、8品目のうち機械部品と鋼板は自分の欄にあるので、鉄鋼・ガラス・化学品・プラスチック・工具・板材の6品目で 10 欄。12 欄からはマップの貨物から取る。
- 品目を届けて効き目を見るなら、届けやすい品目（板材・鉄鋼など近くに作る産業があるもの）が先に来る産業を選ぶ。どの品目が付いたかはログの行で分かる。

## entity id の探し方
```
$RT entities --kind industry --grep 自動車   # id と名前。--grep は名前の一部
$RT entities --kind industry --limit 200    # 全部
```
- 出てくる id は産業（INDUSTRY）の entity。試験の `industry` にはこれを渡す。
- 建て替えで entity が変わることがある。その後の行 `industry I -> I'` の I' が新しい id。次のイベントは I' に送り、窓も I' のものを開く。

## 手順
1. 産業の窓を開く（この窓がイベントを受ける）:
   ```
   $RT window --entity <id> --focus
   ```
2. 12 欄:
   ```
   $RT event industry_upgrades.stock_test --param '{"industry": <id>, "stocks": 12}'
   ```
3. ログを見る（下の「ログの読み方」）。`rebuilt ... rebuild ok, 12 stocks` まで出たら、窓のスクリーンショットを撮る:
   ```
   $RT log --grep stock_test --tail 20
   $RT frame --out stock12.png
   ```
   建て替えで窓が閉じたら、新しい id で開き直す。
4. 14 欄、16 欄も同じ（新しい id で `"stocks": 14`、`16`）。数は欄の**合計**（入力と出力の両方）。建て替えのたびに元の産業の結果から作り直すので、16 の後に 12 を送れば 12 欄になる。合計が産業の欄とアップグレードの欄の数以下なら何も足さない（`nothing added ... already N stocks`）。
5. 規則を1つにまとめる形も見るなら `"one": true` を足す（`{"industry": <id>, "stocks": 16, "one": true}`）。
6. 品目を届ける: 付いた品目のどれか1つを、その産業へ運ぶ路線を作るか、近くの産業から運ぶ。少し進める（`$RT run --days 30 --speed 4` など）。産業の窓のブースターの行で、その品目の規則が動いて +5.73% が付くか、在庫の数が減るかを見る。
7. セーブして読み込み直す:
   ```
   $RT save stock-test-16
   $RT load stock-test-16
   ```
   読み込みの後、同じ産業（`entities` で見直す）の窓に試験の欄が全部あり、ブースターが残っているか。
8. 元に戻す:
   ```
   $RT event industry_upgrades.stock_test --param '{"industry": <id>, "reset": true}'
   ```
   `rebuild ok, N stocks (reset, before 16), test stocks 0: none` を見る（N は産業の欄とアップグレードの欄）。

## 何を見るか
| 確かめること | 見るところ |
|---|---|
| 落ちない | イベントの後もゲームが動いている。下の「落ちたとき」 |
| 建て替えが通る | `rebuilt ... rebuild ok, <合計> stocks (wanted <合計>, ...)`。`SHORT` が無いこと |
| 窓が崩れない | 在庫のカードに全部の欄が並ぶ、ブースターのカードに試験の規則が並ぶ、窓が画面からはみ出さない、AoM のカードがエラーにならない（ログに `[AgeOfMobility] plugin ... failed, card left out` が無い） |
| 規則が消費して効く | 届けた品目の在庫が年4回 1つずつ減る、ブースターの行に +5.73% |
| セーブ後も残る | 読み込み直した後の窓と、`$RT log` に AoM のエラーが無いこと |

## ログの読み方
1. 依頼を受けた: `[AgeOfMobility] stock_test: requested <名前> (construction C, industry I): 12 stocks (now 4 stocks), N cargo offered: steel, machines, ...`（候補の品目。マップの貨物は、エンジンの名前を `::/cargos/<名>/<名>.cargo` に揃えて同じ id になるものだけ）（reset なら `reset`、まとめるなら `, one rule`）。
   - `stock_test: ignored: ...` は断った理由（id が違う、ほかの試験の建て替え中、アップグレードの建て替え待ち、包まれていない、入力がオフ、欄の数が 1〜40 でない）。
   - 何も出ないとき: その産業の窓が開いていない（または別の産業の窓）。`event` の答えは「書いた」だけで、届いたかは言わない。
2. 建て替えの中（updateFn）: `[AgeOfMobility] stock_test: built <元の script>: 12 stocks (wanted 12, had 4), added 8: steel, glass, ...; 9 rules (a test booster a stock), cargo from the params`。足した品目はここ。プレビューと建て替えごとに走るので、依頼ごとに Lua 状態ごとに1行だけ。
   - `cargo from the vanilla list` なら params の文字列が届いていない（候補をバニラの一覧から取った）。動きは同じだが、それ自体が分かったこと（文字列の params は保たれない）として記録する。
   - `nothing added to ...: already N stocks / input off / no cargo left` は足さなかった理由。
3. 結果: `[AgeOfMobility] stock_test: rebuilt <名前> (construction C -> C', industry I -> I'): rebuild ok, 12 stocks (wanted 12, before 4), test stocks 8: steel, glass, ...; 9 rules, 8 test boosters (boostFactor 0.0573)`。動いている産業の stock list から数えた値。
   - `; SHORT of the total` が付いたら、欄が合計に届いていない（品目が足りない、または 2 の行を見る）。
   - `rebuild of ... not seen after 60 s: rejected ...` は建て替えが見えなかった（衝突で断られた、エンジンが受け付けなかった、ゲームが止まっていて建て替えが進まない）。直後のエンジンのエラー行を見る。
   - `rebuild ... not sent: <エラー>` は提案が作れなかった（`createProposalReplaceConstruction` のエラー）。

## 落ちたとき
- ゲームが落ちたかは、プロセスが残っているかで見る: `pgrep -f '^\./TransportFever3'`（何も出なければ落ちた）。`$RT status` も答えなくなる。
- `stdout.txt` の最後を見る。最後の AoM の行が `stock_test: requested ...` か `stock_test: built ...` なら、試験の建て替えで落ちた（built の行があれば updateFn は通り、エンジンが結果を受け取るところで落ちた）。assert の文（`slr.` `stocks` `create_proposal_data` など）が出ていれば写す。
- `crash_dump/` に新しい `.dmp` ができる（時刻で見分ける）。
- 落ちたときの欄の数を記録し、1つ前の通った数を上限の候補にする（例: 14 で通り 16 で落ちたら、15 を試してから決める）。
- 落ちた試験は params に残っていないはず（建て替えが通っていない）。読み込み直して、その産業の欄が元のままかを見る。通った後に落ちた（読み込みで落ちる）なら、試験前のセーブに戻す。

## 結果の記録
数ごとに: 落ちたか、`rebuild ok` か、窓のスクリーンショット、規則が効いたか、セーブの後に残ったか。台帳（D-20261117-54）に書き、通った最大の数を `MAX_STOCKS` にする。
