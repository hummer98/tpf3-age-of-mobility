# vehicle_aging（車両の経年劣化）: ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'vehicle_aging' stdout.txt` でこの機能の行が出る。

耐用年数を過ぎた車両は、そこから「最大になるまでの年数」（既定 10 年）かけて、運行費が最大 ×2（毎月の上乗せ請求）、騒音と公害が最大 ×1.5（`makeVehicleSetModifiersCmd`）になる。速さと快適さは変えない。値は仮（MOD 設定で選べる）。
仕組みの説明は `content/features/vehicle_aging.lua` の先頭、計算は `content/features/vehicle_aging/model.lua`。

## 0. 準備
- 耐用年数を過ぎた車両がある、ある程度進んだセーブ（車両の窓の「年数」が耐用年数を超えているもの）を使う。無ければ、古い車両を1台残して何年か進める。
- 新しい車両も何台かあると比べやすい。
- ゲームは起動し直してからロードする（機能ファイルを足したので）。`[AgeOfMobility] game running … vehicle_aging=on` を確かめる。

## 1. 月の集計（毎月1行）
- 月が変わると1行出る:
  `vehicle_aging: month <N> (<年>): <V> vehicles, <A> past their lifespan (factor <=0.25: …, <=0.5: …, <=0.75: …, <=1: …) | modifiers: <S> sent, <k> of <r> kept since they were written, <x> changed by someone else | ageing bill <額> = RAIL …, ROAD … (<nominal か price index in it: …>) | x2 running cost, x1.5 emissions over 10 years (<ms> ms a year)`
- 括弧の中は、price_index がオフなら `nominal`、オンなら `price index in it: getRunningCost holds it, price_index writes it into the models`（運行費は車両の型に物価指数込みで書かれ、この機能の請求にも物価指数が1回だけ入る）。
- 同じ月に2行出たら不具合（2行目は `the rest of the modifier commands sent` だけが正しい。1回の update で送るのは 200 台まで）。
- `failed: …`、`vehicles not read: …`、`ageing bill for … not sent` が出たら行をそのまま報告する。
- `month pass seconds` の行が出たら（1 秒以上かかった）、台数と一緒に報告する。

## 2. 最初の3か月だけ出る計測の行（`measure month`）
オンにしてから3回の月の集計のあとに、各3行出る。
1. `maintenanceState new (…) avg X over n, past lifespan avg Y over m`
   - バニラの整備状態が年齢で下がるかの確認。X と Y がほぼ同じなら、バニラの整備のペナルティは年齢に関係なく、この機能の倍率と二重にならない。Y が明らかに低ければ報告する（倍率を下げる検討が要る）。
2. `getRunningCost x vehicles = … a month; finance table vehicle running costs … a month (price_index's last bill, …) -> ratio R`
   - price_index がオンで1回以上請求した後に比が出る。財務表の額にはこの機能の前の月の請求も入っている（行に額を出している）。price_index は運行費を車両の型に物価指数込みで書くので、`getRunningCost` も財務表の運行費も物価指数込みの額になる（D-20261124-05）。この機能の請求を引いて R が 1 に近ければ、`getRunningCost` は財務表の運行費と同じ額（難易度などの補正と物価指数込み）で、請求の元として正しい。大きくずれていたら報告する。
3. `lifespans of the parts (years = …): P parts of M models with a lifespan; by part: min …, median …, max … years; years x parts: 15.0 x40 (e.g. …), 35.0 x200 (e.g. …) | placeholders of missing models (…): K parts: ::/placeholders/missing_rail_vehicle.mdl x3 (1 s), …`
   - 耐用年数の単位の確認。部品ごとの値（年 × 部品数、例のモデル名つき）が、車両の窓や車両の購入画面に出る耐用年数（年）と合っていれば正しい。2倍・半分などにずれていたら、ゲーム内の時間と暦の関係が想定と違う（報告する）。
   - 以前の行は「異なる値の中央値」で、`min 0.0 … max 684.5` は見つからないモデルの代わり（base の placeholders、耐用年数 1 s / 1e6 s）だった。今は別に数える。代わりのモデルの部品は経年の計算から外す（請求にも倍率にも入らない。代わりだけの車両は係数 0 で、前に付けた倍率は外す）。外された MOD の車両に、プレイヤーの責任でない最大の劣化が掛からないように。
   - 行の `(n of 3)` はその計測の何回目か（1〜3）。

## 3. 騒音・公害の倍率
1. 耐用年数を過ぎた車両の窓を開く。バニラの表示（状態のカードの近く、ModifiersWidget）に「公害 +x%」「騒音 +x%」が出る。
2. 状態のカードの下に「経年劣化」のカード（見出しの横に AoM の札）: 1行目「N年（耐用年数 M年）」と、右端に ⚙＋「+x%」（ランニングコストの上乗せ）・公害のアイコン＋「+y%」（公害・騒音の増加）を赤（negative）で並べる（「+y%」の右に空きが無いこと）。2行目は黄色の棒「a/b年」（耐用年数を過ぎた年数 / 最大になるまでの年数、ツールチップに最大値）。3行目「買い替えると元に戻ります。」。x = 100 × f、y = 50 × f（既定値のとき）。耐用年数の前の車両は「耐用年数まで あと N年」の1行（グレーの字）。
   - 赤いアイコン（⚙・公害）に色が乗っていること（card_ui.css.lua !aom-negative-indicator ImageView）。棒が黄色であること（!aom-aging-bar）、棒がカードの横幅いっぱいに伸びること（短ければ報告）。乗らなければ報告する。古い車両と新しい車両の混じった編成では、年数は一番古い部品のもの。
3. 速さ（最高速度）の表示が変わっていないこと。
4. 車両の購入画面・路線の車両一覧で、その車両の公害・騒音の値が上がっていること（vehicle_store_util が modifiers を掛ける）。

## 4. セーブ後も倍率が残るか
1. 月の集計で `modifiers: <S> sent` が 1 以上の月のあと、セーブしてロードし直す。
2. 次の月の集計の `<k> of <r> kept since they were written` を見る。k = r なら残っている。
3. k < r で `<x> changed by someone else` が増えたら、ロード（または整備）で倍率が消えている。その月にこの機能は倍率を付け直す。毎月起きるなら報告する（月の初めまで倍率が無い期間ができる）。
4. x > 0 の月は次の行が出る: `vehicle_aging: month N: changed by someone else: x (y of them last month too), e.g. <id> (now p … n …, written p … n … x… in month …; state …, line …, n parts, <モデル>[, placeholder model]); …`。now が 1 / 1 なら倍率が消えた（リセット）、別の値ならほかの何かが書いた。y が x に近ければ毎月同じ車両で、コマンドが効いていない。placeholder model（見つからないモデル）の車両ばかりかどうか、車両の id を車両の窓で確かめて報告する。
5. 月の間にも倍率を見直す（2026-11-16 から、月に5回・約5日ごと）。2046-11〜2047-03 の確認では船だけが毎月 4〜10 隻、月の途中で 1 / 1 に戻っていた（原因は C++ 側で不明）。戻った船を見つけたときだけ次の行が出る: `vehicle_aging: month N, look L of 5 between the passes: x vehicles' scales found changed by someone else (r of them reset before), y sent again[, z not back at their base, left to the month pass], e.g. <id> (<モデル>, <輸送手段>[, reset before]; now p … n …, written p … n … d days ago; line …, state …, load state …, stop …, days at terminal …, depot …, days in depot …, maintenance station …, doors open …, stopped …, sell on arrival …, last departure d days ago (<生の値>), maintenance …)`。付け直すのは 1 / 1（または付ける前の値）に戻った車両だけ。それ以外の値は月の集計に任せる（倍率が積み上がらないように）。
   - r（前にも戻った台数）が大きければ毎月同じ船、小さければ毎月ちがう船。`last departure` の生の値がゲーム内の ms でなければ日数はでたらめになるので、生の値も見る。
   - 見ること: 船だけか。`load state`（0 None / 1 Arrived / 2 Unloading / 3 Loading / 4 WaitForScheduledDeparture / 5 Departing の見込み）と `last departure … days ago`、`days at terminal` が揃って同じ値（港に着いた直後、出た直後など）なら、その瞬間に戻されている。`depot` が入っていれば車庫・整備。
   - 次の月の集計の `<x> changed by someone else` の後ろに `(and n found and put back between last month's passes)` が付く。月の途中で直したぶんの数。月初めの x は、月の最後の見直しのあとに戻った数なので、前より小さくなるはず。

## 5. 維持費の請求
1. 財務の窓の「車両の運行費」（MAINTENANCE / VEHICLE、輸送手段ごと）に、月の集計の `ageing bill` の額が入る。
2. 物価指数がオンなら、getRunningCost が物価指数込みなので、この請求額にも物価指数が1回だけ入っている（price_index は運行費の行に上乗せしない。D-20261124-05）。翌月の price_index の請求の行（`price_index: bill …`）の `vehicle running` の額にはこの請求額も入るが、上乗せはかからない。
3. 車庫に入れた古い車両・止めた古い車両にも、今は上乗せを請求している（全車両を数える。price_index の乗務員費と同じ扱い）。バニラが車庫の中の車両に運行費をかけないなら、計測行の比（2.）がその分ずれる。車庫の中の古い車両の運行費（車両の窓の収支）が 0 かどうかを見て報告する（0 なら外す）。
4. AoM ウィンドウの「経済」タブに「車両の経年劣化」の行と、`耐用年数を過ぎた車両: n台（全m台）。直近の月の経年分の請求（年）: 額` が出る。

## 6. オフにしたとき
1. 設定で「車両の経年劣化」をオフにしてロードする。
2. `vehicle_aging: switched off: <n> vehicles' noise and pollution scales put back, <m> left (changed by someone else since)` が1回出る。
3. 古い車両の窓から「公害 +x%」が消える（ほかの MOD が付けた倍率があれば、それは残る）。この機能の行も出ない。
4. 月の集計と請求は出なくなる。

## 7. 買い替え・更新
- 古い車両を置き換える（買い替え・更新）と、次の月の集計でその車両は倍率が付かない状態に戻る。同じ車両のまま部品の購入時刻が新しくなったときは、付けた分を外すコマンドが送られる（f = 0）。新しい車両になったときは、古い車両の記録が消える。どちらになるか（`modifiers: <S> sent` が増えるか）を確かめる。

## 8. 車両の耐用年数（vehicle_lifespans）
- ゲームを再起動してからロードする（読み込み時の変更）。ログに `vehicle_lifespans: RAIL lifespan 20.0 -> 35.0 years (first: ::/vehicle/...)` のような行が輸送手段ごとに1行ずつ出る（読み込みの Lua 状態の数だけ繰り返すことがある）。
- 車両の購入画面で、鉄道の車両の耐用年数が 35年（設定）、バス 15年になっているか。トラムはバニラのまま（多くは25年）。トラックの 17.5〜20年、飛行機の 29年など、バニラの方が長い値は変わらない。
- 買ってある鉄道の車両の窓に「鉄道の車両は長持ちします（耐用年数 35年）」が出るか（経年劣化がオンなら「経年劣化」のカードの「耐用年数まで あと N年」の下、オフならその1行だけ）。路線の窓の「年齢」の残りの年数も伸びているか。
- 計測行（2. の3行目）の年数の中央値と最大値が、上の値と合うか（単位の確認）。
- バニラが耐用年数を年齢の表示以外に使っているか（売却額・故障・通知など）は分かっていない。古い鉄道車両の売却額が変わったら報告する。
- ほかの MOD の車両は、名前が `<modId>::/` で始まるものとして見分けている。「バニラの車両だけ」にしたとき MOD の車両が変わらないか、ログの `(first: …)` の名前で確かめる。
