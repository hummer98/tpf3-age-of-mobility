# 低公害型のメンテナンス設備（clean_maintenance）: ゲーム内での確認

機能: 道路・鉄道・船のメンテナンス設備に、低公害型を建設メニューの別の項目として追加する（1970年から）。
アイコンは標準型に緑の葉のバッジ（車庫の clean_depot と同じ作り）。

| | 中身 | 公害・騒音 | 維持費 | 設定 |
|---|---|---|---|---|
| 道路・鉄道（この文書では「緑地付き」、コードでは woodland。ゲームの画面では船と同じ「低公害型」） | D-20261227-06。75 m 四方の敷地の中央にバニラの建物、周りに木、通路 1 本 | ×0.2 | ×2 | 2 つの倍率で変わる |
| 船 | バニラと同じ見た目 | ×0.3 | ×3 | 固定（`logic.CLEAN_FACTORS`） |
| 0.11 までに建てた道路・鉄道の低公害型 | バニラと同じ見た目。新しくは建てられない | ×0.3 | ×3 | 固定 |

建設費はどれもバニラと同じ。

## 仕組み（確認するときに知っておくこと）

### 緑地付き（道路・鉄道）

- この MOD の construction: `hummer_age_of_mobility::/features/clean_maintenance/road_maint_woodland.con` と `rail_maint_woodland.con`
  （中身は `woodland_con.lua`）。ファイルのままでは template も menuCategory も無いので、メニューに出ない。
  機能がオンのとき、loadConstruction modifier が template を 2 つ（1970-1980、1980-）と倍率を入れる。
- `woodland.script.lua` がバニラの updateFn を呼び、騒音・公害と維持費に倍率を掛け、2 つ目の部品（subconstruction）として
  木・地面・衝突の形を加える。配置は `woodland_layout.lua`（種を固定した計算なので、建て直しても同じ並び）。
- 木の種類は地図の気候で替わる。位置・本数・大きさはどの気候でも同じ。選ぶ項目は無い。
  気候は、ゲームが .con を読むとき modifier に渡る設定（config dict の `climate`、例 `::/climates/dry/dry.clima`）から読み、
  倍率と一緒に updateScript の params に載せる。読めない・知らない気候は温帯にし、ログに 1 行出す。
  機能がオフのときは params が届かないので、スクリプトがゲームの `api.res.getBaseConfig().climate` を見る。それも読めなければ温帯。
- 温帯以外は、その気候の札（モデルの categoryList の `<気候>.clima`）を持つ種類だけを使う。その気候の地図に生える木にそろえるため（見た目の理由）。
  本体は札が合わない木を `modelRep.setVisible(false)` にするが、それで建物の部品まで隠れるとは言えない:
  温帯の並びの shgl_oak_01 は札が `{ "" }` でこの扱いなのに、温帯の地図で、緑地付きの部品としては描かれた（2026-12-26 の e2e の絵）。
  札が別の気候だけの木がどうなるかは見ていない。

木の種類と本数（道路／鉄道。`woodland_layout.lua` の `summary(kind, climate)` で同じ数が出る）:

| 気候 | 木（93／102 本） | 低い木（38／43 本） |
|---|---|---|
| 温帯 | eu_lnd_01 10／8、sct_pn_01 15／9、brleaf_05 1／8、brleaf_08 13／19、confr_02 9／9、brleaf_02 4／4、shgl_oak_01 35／43、sgr_mpl_01 6／2 | hzl_01 7／12、bsh_02 14／10、hdg_01 9／7、bshgr_01 8／14 |
| 亜寒帯 | confr_02 28／30、brleaf_05 7／4、brleaf_08 22／24、brleaf_07 25／30、apple_01 11／14 | hzl_01 10／15、bsh_03 9／11、bsh_04 19／17 |
| 熱帯 | brleaf_04 13／15、krn_stwt_01 17／12、brleaf_07 6／15、pc_tr_01 29／20、ヤシ dt_plm_01 7／10・plmt_01 7／9・smpl_plm_01 9／10・ch_f_plm_01 5／11 | bsh_01 15／21、crl_plm_01 11／10、bn_plt_01 12／12 |
| 乾燥 | confr_03 13／12、confr_05 37／43、confr_04 43／47 | bsh_02 6／11、bsh_03 8／7、sbrsh_01 5／8、confr_06 11／8、bshgr_01 3／7、サボテン cts_01 2／1・cts_02 3／1 |

- 木の公害は、エンジンがモデルの値（木 1 本 -0.1）から作る。部品には排出を書かない（0 を書くと 0 が勝つ）。
  合計は道路 -13.1（131 本）、鉄道 -14.5（145 本）。騒音は 0。

### 船と、前の低公害型

- loadConstruction modifier が3つの .con（`depots/{road,rail,water}/*_maint_station.con`）の時代ごとの型
  （template、1900-1940 / 1940-1980 / 1980-）を1つずつ写し、写しに params `hummer_aom_clean_maint_item`（あれば低公害）、
  バッジ付きのアイコン、名前「…（低公害型）」、縮めた静的な attributes、建てられる年 max(バニラの年, 1970) を付ける。
  1900-1940 の写しと、道路・鉄道の写し全部は、建てられる年が空（1970-1970）で、メニューには出ないが一覧には残る
  （写しの並びをそろえ、前に建てた設備が持つ template の番号と params を有効なままにする）。
- `updateScript` は `hummer_age_of_mobility::/features/clean_maintenance/maint.script@updateFn` に向ける。
  このスクリプトはバニラの updateFn をそのまま呼び、低公害型のときだけ結果の
  `subconstructions[*].metadata.emissions`（空き／満杯の2段の騒音・公害）と `maintenanceCost` を掛ける。
- 前の版（建てるときの「型: 標準／低公害」の選択、1900年から）で低公害を選んで建てた設備は、セーブに
  params `hummer_aom_maint_type = 2` を持っている。ラッパーはこれも低公害として扱うので、年によらず低公害のまま。
  .con にはもうこの選択が無いので、新しくは選べない。
- 公害・騒音の値は emissions.script.tl がこのサブ構造物の metadata から読む（モデルの metadata は使われない）ので、
  モデルの複製は要らない。

## 手順

1. ゲームを再起動する（ビルド id が変わるので必須）。ログに
   `[AgeOfMobility] clean_maintenance: road woodland maintenance building: 2 template(s) from 1970 (pollution/noise x0.2, upkeep x2), temperate trees (config dict: ::/climates/temperate/temperate.clima)`（road / rail。気候は地図のもの）と、
   `[AgeOfMobility] clean_maintenance: water maintenance building: 3 clean template(s) added from 1970 (pollution/noise x0.3, upkeep x3), updateFn ...`
   （road / rail は `added for buildings of older saves, not in the menu`）が出ること（Lua 状態ごとに1回ずつ出るので、同じ行が数回あってよい）。
2. **1969年以前のゲーム**で、建設メニュー > 道路の建物（鉄道の建物・港湾の建物）を開く。
   - メンテナンス設備は標準型1つだけ。低公害型（緑の葉のバッジ）は出ない。低公害型の車庫も出ない。
   - 標準型に「型」の選択が出ない（前の版の選択が消えている）。
3. **1970年**になったら（新しいゲームを1970年で始めてもよい）、
   - メンテナンス設備の標準型の隣に、緑の葉のバッジの低公害型が出る（道路・鉄道・船とも）。車庫も同じ。
   - 名前はどれも「…（低公害型）」。道路・鉄道にも 1 つずつだけで、説明に「周りの森が…」とある（前の低公害型は出ない）。
   - 説明に倍率（道路・鉄道 0.2 と 2、船 0.3 と 3）が出る。騒音 / 公害の表示は道路 4 / 8、鉄道 4 / 10、船 6 / 15、
     維持費は道路・鉄道 2倍、船 3倍。
   - 1980年に、1970年代の型から1980年の型に入れ替わる（項目は1つのまま）。
4. **先に、メンテナンス設備のある既存のセーブを読み込む。** 設備は標準型も含めて全部このスクリプトを通るので、
   読み込みが壊れていると既存の設備まで巻き添えになりうる。ロードでき、既存の標準型の公害・維持費がバニラのままで、
   ログに `clean_maintenance: the original updateFn ... could not be loaded` が無いこと。
5. **前の版で1970年より前に低公害を選んで建てた設備（古いセーブ）**: 読み込んで、維持費が標準型の3倍・
   公害と騒音が 0.3倍のまま（Industry Pollution Display の窓で見る）。設備を作り直す操作（隣に道をつなぐなど、
   updateFn が走る操作）の後も低公害型のままであること。ここが標準型に戻るなら、エンジンが .con に無い params を
   作り直しのときに捨てている（報告する）。
6. 低公害型と標準型を1つずつ建てる。建てられない・赤い表示（updateFn のエラー）が出たら、ログの
   `clean_maintenance: the original updateFn ... could not be loaded` / `updateScript params without` の行を見る。
   そのときは機能をオフにして再起動すれば、バニラの updateScript に戻る。
7. 建てた設備のウィンドウで維持費を見る: 緑地付きが標準型の2倍、船の低公害型が3倍。
8. 公害: Industry Pollution Display（車両基地・メンテナンス設備のウィンドウ）で、緑地付きの公害・騒音が標準型の 0.2倍、船は 0.3倍。
   車両を割り当てて満杯に近づけたときも同じ倍率（2段とも縮めている）。公害のレイヤーでも周りが薄い。
9. 建てた低公害型の「設定」タブに型の選択が出ない（建てた後には変えられない）。
10. AoM ウィンドウ > 公害と産業 のタブの「低公害型の設備」の欄に、「低公害型のメンテナンス設備（道路・鉄道）」「低公害型のメンテナンス設備（船）」「低公害型の車庫」の 3 行がある。
    道路・鉄道の倍率は設定どおり（初期設定 ×0.2）。船は設定を変えても ×0.3 のまま（`logic.CLEAN_FACTORS`）。
11. 緑地付きを建設メニューから道・線路に付けて置く: 敷地の手前の縁が道・線路の横に来て、建物が道の高さに合い、
    木の根元が地面に付いて見える（平地と坂）。

## 自動ゲーム内テスト（e2e）: 緑地付き

前提: 1970年以降の新しいゲーム、平らな所に道 1 本と線路 1 本。保存しない。

1. ログ: 手順 1 の 2 種類の行。ERROR 0。
2. 建てる: 上の 2 つの .con を params `{ year = 1970 }` で。道・線路に正面（建物の -y 側）を向け、中心線から建物の中心まで
   道路は「39.5 m + 道の全幅（歩道を含む）の半分 + 1 m」以上、鉄道は 38 m 以上あける。39.5 m は、建物の中心から敷地の手前の縁まで。

   | 道 | 全幅 | 中心線から |
   |---|---|---|
   | 町の細い道（xsmall） | 14 m | 47.5 m |
   | 小（郊外／町） | 14／16 m | 47.5／48.5 m |
   | 中（郊外／町） | 22／24 m | 51.5／52.5 m |
   | 大（郊外／町） | 30／32 m | 55.5／56.5 m |

   実際に試したのは標準の中道路だけで、48.5 m は衝突で断られ、53 m で建った。ほかは道の定義（street_template の車線と歩道の幅の和、build 40464）からの計算。
   曲線の内側では、半径 100 m でさらに 7 m あける（敷地の幅 75 m の分だけ道が近づくため）。
   建設費はバニラの標準型と同じになる。
   船は `::/depots/water/water_maint_station.con` に params `{ hummer_aom_clean_maint_item = 1, year = 1970 }`。
3. 設定が届いたか（読むだけ。GUI の Lua）:

```
local rep = api.res.constructionRep
local d = rep.get(rep.find("hummer_age_of_mobility::/features/clean_maintenance/road_maint_woodland.con"))
local p = d.updateScript.params
return { p.kind, p.hummer_aom_clean_maint.emissions, p.hummer_aom_clean_maint.maintenance, #d.constructionTemplates }
```

   見込み: `road, 0.2, 2, 2`。機能オフのときは `hummer_aom_clean_maint` が無く、上の式はエラーになるので、次で読む
   （オンでもオフでも使える。見込みはオンで `true, 2`、オフで `false, 0`）:

```
local rep = api.res.constructionRep
local out = {}
for _, k in ipairs({ "road", "rail" }) do
	local d = rep.get(rep.find("hummer_age_of_mobility::/features/clean_maintenance/" .. k .. "_maint_woodland.con"))
	out[k] = { d.updateScript.params.hummer_aom_clean_maint ~= nil, #d.constructionTemplates }
end
return out
```

   名前の訳（日本語と英語の両方で）: 建設メニューに出る名前は template の `desc.name`、建てた後の種類の名前は `description.name`。

```
local rep = api.res.constructionRep
local out = {}
for _, k in ipairs({ "road", "rail" }) do
	local d = rep.get(rep.find("hummer_age_of_mobility::/features/clean_maintenance/" .. k .. "_maint_woodland.con"))
	local t = d.constructionTemplates_native:at(1) -- the build menu reads it this way
	out[k] = { d.description.name, t.desc.name, t.desc.description }
end
return out
```

   合格: `DEPOTS_…` の鍵や英語のまま（日本語のとき）が残らず、template の名前がバニラの名前 + （低公害型）（英語は (clean)。船と同じ鍵 `template_name`）。
   説明の訳がまだ無い言語では、説明の AoM の部分だけが英語になる。
4. 配置の 1 行（読むだけ）: `return require("hummer_age_of_mobility::/features/clean_maintenance/woodland_layout.lua").summary("road")`
   → `trees 93, shrubs 38`（鉄道は `"rail"` で `trees 102, shrubs 43`）。2 つ目の引数に気候（`"dry"` など）を渡すと、その気候の種類が出る。省くと温帯。
5. 排出（読むだけ。`<con>` は建てた construction の id。時間を 10 秒ほど進めてから。止まっている間は建物が 0 / 0）:

```
local out = {}
for i, s in ipairs(api.engine.getComponent(<con>, api.type.ComponentType.CONSTRUCTION).subconstructions) do
	local e = api.engine.getComponent(s, api.type.ComponentType.EMISSION_EMITTER)
	out[i] = e and { s, e.noisePower, e.pollutionPower } or { s, "none" }
end
return out
```

   合格: 1 つ目（建物）が道路 4 / 8、鉄道 4 / 10。2 つ目（緑地）が道路 0 / -13.1、鉄道 0 / -14.5。船の低公害型は 6 / 15。
6. 整備: 路線の近くに道路の緑地付きを建てて 3 か月進め、範囲の中の車両の `TRANSPORT_VEHICLE` の `maintenanceStation` が、1 台以上、建物の部品の id になる。
7. 0.11 までのセーブ: 道路・鉄道の低公害型を建てたセーブが読め、排出が道路 6 / 12・鉄道 6 / 15 のまま。ERROR 0。
8. 機能オフ: 緑地付きを建てて試験用のセーブに保存 → 機能をオフにして起動し直し、読み込む。ERROR 0、緑地付きがメニューに出ない。
   手順 3 の 2 つ目の式が `false, 0`。
   2026-12-27 の結果（afd422db、build 40464、乾燥の地図）: ERROR 0。建ててあった緑地付きの木は乾燥のまま。オフで新しく建てた 1 棟は温帯の木になった
   （気候が params で届かず、`api.res.getBaseConfig().climate` の予備の道も効かなかった）。
   建ててあるものの作り直しは見ていない（温帯の木に替わる見込み【推測】）。
9. 前の低公害型（0.11 までに建てたものと同じ形）を今の版で建てる: `::/depots/road/road_maint_station.con`（鉄道は `::/depots/rail/rail_maint_station.con`）に
   params `{ hummer_aom_clean_maint_item = 1, year = 1970 }`。木は付かず、排出が道路 6 / 12・鉄道 6 / 15。
10. この MOD を外したとき: 試験用のセーブで、MOD を外して読み込む。
    2026-12-27 の結果（cb7bf27d、build 40464）: 読めた。緑地付きの construction は `::/placeholders/generic.con` に置き換わり、
    読み込んだ直後は、建物・木・排出が残っていた。
    時間を進めた後・保存し直した後・MOD を入れ直した後・作り直した後は見ていないので、「外しても残る」とは言い切らない。

### 気候ごとの木

温帯・亜寒帯・熱帯・乾燥のそれぞれで、気候を選んで新しいゲームを作り（1970 年以降、平らな所に道と線路）、道路と鉄道の緑地付きを 1 つずつ建てる。保存しない。

1. ログの `… trees (config dict: …)` がその気候で、`no trees for the climate` が無く、ERROR 0。
2. どの気候が選ばれたか（読むだけ。GUI の Lua）。1 つ目が 2 つ目の気候の名前で、3 つ目（見つからないモデル）が空:

```
local rep, layout = api.res.constructionRep, require("hummer_age_of_mobility::/features/clean_maintenance/woodland_layout.lua")
local d = rep.get(rep.find("hummer_age_of_mobility::/features/clean_maintenance/road_maint_woodland.con"))
local climate, missing = d.updateScript.params.hummer_aom_clean_maint.climate, {}
for _, id in ipairs(layout.modelIds(climate)) do
	if api.res.modelRep.find(layout.modelRef(id)) < 0 then missing[#missing + 1] = id end
end
return { climate, api.res.getBaseConfig().climate, missing, layout.summary("road", climate) }
```

3. 排出（上の手順 5 の式）: どの気候でも、緑地が道路 0 / -13.1、鉄道 0 / -14.5。
4. 絵: 斜め上から全体、道の側から目の高さ、真上の 3 枚。見る所:
   - 四方が木で埋まり、地面が大きく空いて見えない（木が隠れていると、そこだけ土が見える）
   - 木が建物・庭・通路・道・線路に掛からない
   - 亜寒帯は高い針葉樹と広葉樹、熱帯は広葉樹の間にヤシ、乾燥は針葉樹が主でサボテンが数本。1 種類だけに見えない
   - 乾燥は約半分が細い小さな針葉樹（confr_04）なので、苗木の畑のように見えないか
   - 離れたとき、低い木から先に消えても森に見える

2026-12-27 の結果（afd422db、build 40464、絵で判定）: 4 気候とも、ログの気候が地図どおり、緑地が道路 0 / -13.10・鉄道 0 / -14.50、ERROR 0、四方が木で埋まって森に見えた。
乾燥の細い針葉樹は混ざって見え、苗木の列には見えなかった。熱帯は低めだが森に見えた。起動し直さずに別の気候の地図へ替えたときは未確認。

## オフにしたとき（セーブの互換）

- 緑地付き: .con は MOD にあるので読める。メニューには出ない。updateFn が走り直すと、倍率が届かないので標準型の値になり、木は付いたまま（種類は温帯になる見込み。オフで新しく建てたものは温帯になった）。
- オフにして再起動すると、バニラの .con はそのまま読まれる（低公害型の項目は出ず、updateScript もバニラ）。
- 建てた低公害型は、セーブに params `hummer_aom_clean_maint_item`（前の版で建てたものは `hummer_aom_maint_type = 2`）を持ったまま残る。バニラの updateFn は知らない params を読まないので、
  エラーにはならない。
- 公害・騒音・維持費の値がどうなるかは、エンジンがロード時に updateFn を走らせ直すかで決まる（未確認）:
  - 走らせ直さない場合: 建てたときの値（低公害の値）のまま。設備を作り直す（設定の変更・アップグレードなど、updateFn が走る操作）と標準型の値になる。
  - 走らせ直す場合: ロードした時点で標準型（バニラ）の値になる。
  - どちらでも、もう一度オンにすれば、params が残っているので次に updateFn が走ったとき低公害型に戻る。
- 低公害型で建てた設備はテンプレートの番号 3〜5 を持つ。オフにすると .con のテンプレートは 3 つだけになり、番号が範囲の外を指す
  （車庫も同じ）。バニラの createTemplateFn は建てるときにしか番号を読まないので害は無いはずだが、オフにしてロードし、
  その設備を作り直してもエラーにならないことを確かめる。
- 確かめ方: 低公害型を建ててセーブ → 機能をオフにして再起動 → ロードして、手順4・5の値が変わったかを見る。
- MOD の倍率の設定（×0.3 → ×0.1 など）を変えたときも同じで、既存の設備に効くかどうかは updateFn が走り直すかによる。

## 他の MOD との関係

- 緑地付きはこの MOD の .con なので、ほかの MOD がバニラの `road_maint_station.con`・`rail_maint_station.con` を変えても
  （建設費・維持費・年・見た目など）、緑地付きには届かない。バニラの updateFn は `require` で直に呼ぶので、
  スクリプトのファイルそのものを差し替えた場合だけ、緑地付きの建物にも効く。
- updateScript を差し替えて、バニラのスクリプトを `require` で直に読むので、他の MOD がバニラのメンテナンス設備の
  スクリプトに掛ける loadScript modifier は通らない（Drive-in Warehouses 1.4 が同じ理由で loadScript 方式に変えた）。
  2026-11-16 の購読 MOD には、メンテナンス設備のスクリプトを包むものは無い。
- 別の MOD が .con の updateScript を自分のスクリプトに向けた場合は、そのスクリプトを包む（後に読まれた側が勝つ順序でも、
  こちらが先なら向こうがこちらを包む）。updateScript がこの MOD のラッパーなのに印（params）が無い場合は何もしない。
- 将来の選択肢: エンジンに `loadScript` modifier があると確かめられれば、バニラの updateFn をその場で包む方式にでき、
  require とグローバル data の扱いが要らなくなる（バイナリの文字列には `loadScript` が見当たらなかったので、今は使っていない）。
