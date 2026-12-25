# cargo_base_fare（貨物の基本料金）: ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'cargo_base_fare' stdout.txt` でこの機能の行が出る。

貨物 1 個の運賃に、届け先に着いたとき 1 回だけ、基本料金 F を足す（D-20261216-05）。運賃のイベント `OnCalcTicketPrice`（id `TransportVehicleSystem`）に、その 1 個の倍率 `[i] = 1 + F ÷ basePrice[i]` で答えるので、運賃は `basePrice + F` になる。品目・届け先（町の建物・産業・そのほか）で分けない。旅客には答えない。basePrice が無い・0 以下・数でない個には答えない（倍率 1）。

- F は 1900 年のお金の固定額: 設定「基本料金（km 換算）」の `0.25 km` = 950、`0.5 km`（初期設定）= 1,900、`1 km` = 3,800（バニラの貨物の単価 3.8 $/m × 距離）。バニラの設定「貨物の収入」には連動しない。
- 物価指数はこの機能では掛けない。price_index の `[0]` を core が全部の個の `[i]` に畳む（`core/dispatch.lua` の `foldFare`）ので、基本料金は F × 物価指数になる。生鮮の割増（cargo_freshness、×1.3 まで）とは掛け算で一緒に効く（基本料金にも割増が掛かる）。
- 計算は `content/features/cargo_base_fare/fare.lua`、仕組みの説明は `content/features/cargo_base_fare.lua` の先頭。

## 0. 準備
- 新しいゲームで始める。物価指数 1 の場面（1900 年）と、1 でない年の場面を使う。
- ゲームは起動し直してからロードする（機能ファイルを足したので）。`[AgeOfMobility] game running … cargo_base_fare=on` を確かめる。

## 1. 外から読む口（ゲームを変えない。D-20261130-15）
テストプレイ中にも使える（何も送らず、何も書かない。先にゲームを変える命令を送らなくても読める）。リモート操作ツールの `eval`（`--write` なし）で

```
eval 'return require("hummer_age_of_mobility::/features/cargo_base_fare/readout.lua").inspect()'
```

返るもの:

| 項目 | 中身 |
|---|---|
| `on`・`F`・`km` | 機能のオン・オフ、F（1900 年のお金）、F が何 km 分か（F ÷ 3.8 ÷ 1000）。設定が読めないときは `params` に理由 |
| `month` | いま数えている月（ゲームの月の番号） |
| `cur` | その月の数（下の表）。`total` は機能をオンにしてからの数、`summary` は閉じた直前の月 `{ month, v }` |
| `seen` | 同じ個の 2 回目を見分けるために持っている simEntity の数（最大 256） |
| `recent` | 最後の 10 個（古い順）: `sim`（simEntity）・`sl`（stockListEntity）・`line`・`base`（basePrice）・`mul`（答えた倍率。答えなかった個は 1）・`dest`（`town`・`industry`・`other`・`noStock`）・`t`（ゲームの時刻 ms）・`charge` = base × (mul − 1)（基本料金の個は F になる） |
| `perf` | `[月] = { cargo_base_fare = { n, us, max }, cargo_freshness = {…} }`: 運賃のハンドラの呼び出しの回数・合計 µs・最大 µs（core/perf.lua。AoM の「処理時間の計測」がオンのときだけ。月はワーカーが閉じてから入る） |
| `state` | 保存された状態が読めないときの理由 |

`cur`・`total`・`summary.v` の項目:

| 項目 | 中身 |
|---|---|
| `events` | 貨物の運賃のイベントの回数 |
| `items` | その中の個数 |
| `charged` / `noBase` | 基本料金を付けた個数 / basePrice が使えず付けなかった個数 |
| `charge` | 付けた基本料金の合計（1900 年のお金。物価指数と生鮮の割増の前。F × charged） |
| `mulAvg`・`mulMax` | 答えた倍率の平均・最大（物価指数の前） |
| `extreme` | 倍率が 100 倍を超えた個数（basePrice がごく小さい個） |
| `town`・`industry`・`other`・`noStock` | 届け先の種類ごとの個数: 町の建物（TOWN_BUILDING を持つ）、産業（INDUSTRY を持つ）、そのほか（倉庫・駅など）、stockListEntity が無いか負 |
| `repeats` | 同じ simEntity にイベントがもう 1 回来た個数（同じワーカーの書き込み前の分と、状態に残した直近 256 個と照らす） |
| `flushes`・`lateItems` | ワーカーが状態に書いた回数、月が閉じてから書かれた個数（開いている月に入る） |

- ワーカーは数を FLUSH_SECS（10 秒）か 500 個ごとに状態に書くので、直近の数秒の分は、まだ読めないことがある。
- 上の eval は、まだゲームの中で動かしていない【推測: vehicle_aging の readout と同じ読み方】。e2e の最初に 1 回動かして、結果をここに書く。

## 2. 月の行
1 か月に 1 行、その月に貨物が 1 個でも来たときだけ:

`[AgeOfMobility] cargo_base_fare: month N: events E, items I (charged C, no basePrice B) | base charge +X (1900 money, F now F) | multiplier avg A, max M, over x100 K | to town buildings T, industries D, other O, no stock list S | same item again R | flushes f, late items L`

- `+X` は `charge`（物価指数の前）。路線の収入で増えるのは、ほぼ X × 物価指数（生鮮の割増のある個はその分も）。
- 同じ数が `month_summary.v` に入る（テレメトリが読む）。

## 3. e2e で見るところ（ゴールの E1〜E5）
- **E1 直送**: 産業 → 産業（または町）の 1 路線。`recent` の各個で `charge`（= base × (mul − 1)）が F（物価指数 1 の場面）。補助: 路線の収入 − Σ basePrice × 生鮮の倍率 × P ≈ 個数 × F × P（誤差 ±2%）。オン・オフの 2 回の走りの差では判定しない。
- **E2 積み替え**（倉庫を経た荷と、駅での積み替え）: 倉庫や駅に降ろしたときにもイベントが来ていれば、`other` が増え、あとで同じ個が最後の届け先に着くと `repeats` が増える（基本料金が 2 回付いている）。`recent` の `sim` で、同じ個の行が 2 つあるか、`base` が前の区間と後の区間の和か、後の区間だけかを見る。合わなければ、直し方を選ばずに読んだ値を持ち帰る（ゴールの「効かなかったとき」）。
  - simEntity の番号が、届いて消えた貨物から新しい貨物に使い回されると、別の個が `repeats` に入ることがある【推測】。`recent` の `sl`・`line`・`t` で同じ荷か確かめる。
  - 産業の stockListEntity が INDUSTRY を持つ実体かは、ゲームで確かめていない【推測】。産業に届けた個が `other` に入っていたら、`recent` の `sl` を見て、ここに書く。
- **E3 生鮮**: 生鮮の品目を町に届け、`recent` の `mul` は基本料金だけの倍率（生鮮の割増はこの機能の答えに入らず、core が掛け合わせる）。路線の収入 ≈ (basePrice + F) × 1.3 × P。ERROR が出ないこと。
- **E4 1 km**: 設定を `1 km` にした新しいゲームで `F` = 3,800、`recent` の `charge` = 3,800。
- **E5 重さ**: 貨物の到着の多い場面で、`perf` の `cargo_base_fare` の `max` と `us`（月の合計）が `cargo_freshness` より小さいこと。月の行の `items` で個数を見る。ERROR 0。
- 届け先の種類を読むのに、ワーカーごと・stockListEntity ごとに最初の 1 回だけ、部品を 2 つまで読む（TOWN_BUILDING、INDUSTRY）。あとはワーカーの中の表から引く。
