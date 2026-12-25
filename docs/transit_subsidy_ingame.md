# transit_subsidy（公共交通への補助）: ゲーム内で確かめる手順

ログ: TF3 のユーザーデータの `…/crash_dump/stdout.txt`（時刻は UTC）。
`grep 'transit_subsidy' stdout.txt` でこの機能の行が出る。

旅客を運ぶ路線（バス・トラム・旅客列車・旅客船・旅客機）の車両の費用の一部を、毎月、補助金（財務の補助金の行）として払い戻す。割合は地域と年代（`content/features/transit_subsidy/rates.lua`、仮の値）× 設定の倍率（×0 / ×0.5 / ×1 / ×2）。
仕組みは `content/features/transit_subsidy.lua` の先頭、計算は `transit_subsidy/model.lua`、旅客の分け方は `transit_subsidy/fleet.lua`。

## 0. 準備
- 割合が 0 でない年代のセーブを使う（欧州なら1960年代以降、北米・日本なら1970年代以降）。バスか旅客列車の路線と、できれば貨物の路線もあるもの。
- ゲームは起動し直してからロードする（機能ファイルを足したので）。`[AgeOfMobility] game running … transit_subsidy=on` を確かめる。
- 物価指数（price_index）はオンのままにする（二重計上がないかを一緒に見るため）。

## 1. 最初の月: 起点
- ロード後、最初の8日以降に1行: `transit_subsidy: ledger <年-月>: starting point`。補助はまだ出ない。

## 2. 毎月の行（8日以降の最初の確認で1行）
- `transit_subsidy: subsidy <前の月>..<今の月>: rate 40.0% (table 40.0% x 1) | vehicle rows spent <額>, passengers' part <額> (ROAD <支出> x <旅客の割合> = <旅客の分> -> <補助>; RAIL …) -> subsidy <合計> | <P> of <V> vehicles carry passengers on a line`
- 確かめること:
  1. `rate` が地域と年代の表どおりか（欧州 1960年代 10%、1970年代 25%、1980年代以降 40%／北米 1970年代以降 20%／日本 1970年代以降 5%）。倍率の設定を変えたら `x` の後ろと rate が変わる。
  2. 貨物だけの路線しかない種類（例: 貨物列車だけの RAIL）の割合が 0.0% で、補助が 0 か。
  3. 旅客の路線しかない種類は 100.0% 近く。路線に入っていない車両（車庫で止めたままのバスなど）は旅客に数えない。
  4. `vehicle rows spent` が、同じ月の price_index の `bill …` 行の `nominal: … vehicle running …, vehicle maintenance …` に、price_index 自身の請求（乗務員の固定費。運行費は車両の型に物価指数を書き、整備費はバニラが運行費から出すので、どちらも差額の請求は無い）を足したくらいになっているか（`vehicle running` には vehicle_aging の請求も入っている。この機能は、プレイヤーが実際に払った運行費・整備費の行の額から出す）。
- 同じ月に2行出たら不具合。`WARNING` の行が出たら、行をそのまま報告する。
- `ledger and fleet read ms` の行が出たら（財務表と車両の読み取りに 50 ms 超）、車両数と一緒に報告する。
- `running cost unreadable for N vehicles` が出たら報告する（その車両は乗務員の固定費だけで重みをつけている）。
- 重みの乗務員の固定費は、price_index が請求する額と同じく輸送手段ごと（`core/price_index.lua` の `crewYear`。バス・トラック = ROAD は 0.4 倍、トラム = TRAM は 0.7 倍、D-20261216-17）。1 台ごとに、自分の輸送手段の額を足す。price_index がオフなら乗務員の分は 0。

## 3. 財務の窓
- （未確認）補助金の行（バニラの「補助金」）に、旅客の路線の種類（バス・鉄道など）ごとにプラスの額が入るか。入る場所が補助金の行でなかったり、種類ごとに分かれなかったりしたら、どこに出たかを報告する（記帳は JournalEntry の SUBSIDY、carrier つき）。
- 毎月の補助の額が、2. のログの `subsidy <合計>` と合うか。
- 運行費の行の額が、この機能をオフにしたときと同じ程度か（補助は運行費の行から引かれず、別の行に入る）。

## 4. 二重計上がないか（price_index と一緒に数か月）
- 3か月以上進めて、price_index の `bill …` 行の `own entries taken out` と `nominal` が、この機能を入れる前と同じように安定しているか（補助の額が price_index の名目に混ざると、nominal が補助の分だけ減って見える）。
- price_index の `nominal x3 or more against the last bill` の警告が出ないか。
- TRAM と ROAD の行が同じに読まれるセーブ（price_index の行に `rows read once: TRAM = ROAD`）では、この機能の行に TRAM が出ず、ROAD の旅客の割合にトラムも入っているか。

## 5. 年が変わるとき
- 12月から1月をまたぐ月の行が1本出て、額が前後の月とほぼ同じか（財務の表は会社の全期間を1列で読むので、年の変わり目で抜けも重なりもしないはず）。

## 6. 時代紹介の行
- 割合が変わる10年（欧州は1960・1970・1980年代、北米・日本は1970年代）の時代紹介（ポップアップ・通知）の「この MOD の変更」の最後に、`公共交通への補助 10% → 25%： …` の行が出るか。倍率 ×2 なら `20% → 50%`。
- この機能をオフにすると出ないか。×0 でも出ない。

## 7. 地域を途中で変えたとき
- 設定で地域を変えると、5年かけて割合が移る（例: 欧州 40% → 日本 5% なら、2年半で約 22.5%）。割合は払う区間の前の月で決まり、毎月の行の `table` の値が月ごとに少しずつ動くか。
- 時代紹介の行は今の地域の表の値を出す（移行中の混ざった値ではない）。era_and_region をオフにしても、保存された地域（無ければ欧州）の割合で払い続け、時代紹介の行は出ない（時代紹介そのものが出ないため）。

## 7b. 旅客の割合の近似
- 種類ごとの旅客の割合は、車両の運行費（getRunningCost。物価指数は車両の型に書いてあるので、そのまま使い、掛け直さない）と乗務員の固定費の比で分けている。経年劣化の上乗せは比に入れず、車庫で止めた車両も数える。古い貨物車と新しいバスが混ざると旅客の割合が少し小さめに出る（払う総額は行の支出どおり）。割合が明らかにおかしい種類があれば、車両の構成と一緒に報告する。

## 8. オフ
- オフにしたセーブでは `transit_subsidy` の行が出ず、補助金の行に何も入らない（バニラのまま）。

## テレメトリ
- `transit_subsidy.month_summary` に、`rate`・`rate_table`・`mult`・`spent`（車両の行の支出）・`cost`（旅客の分）・`subsidy`（補助）・種類ごとの `spent_road`・`cost_road`・`subsidy_road`・`share_road` など、`vehicles`・`pass_vehicles`・`cal_month`・`cal_to_month` が数値で入る（月は price_index と同じく、前の読み取りのゲーム時刻の月）。
