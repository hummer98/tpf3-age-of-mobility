# 版の番号と release の手順

## 版の番号

- 置き場所は `content/core/version.lua` の1か所（`return "0.9.0"`）。書式は semver の `MAJOR.MINOR.PATCH`（先頭の 0 なし、接尾辞なし、MINOR と PATCH は 99 まで）。
- 手で書き換えない。`tools/release.py` が上げる。
- `mod.json` の `revision`（整数）は `tools/generate.lua` が版から作る: `MAJOR * 10000 + MINOR * 100 + PATCH`（0.9.0 → 900、1.2.3 → 10203）。版の順に増えるので、`tools/stage.py` の「アップロード済みより大きい revision」の確認と合う。
- 起動ログ（`stdout.txt`）に `[AgeOfMobility] running v0.9.0 (build 1a2b3c4d)` の形で出る（mod.script の runFn、ゲームスクリプトの `game running …`、GUI の `GUI running …`）。release と release の間の版は、最後に出した版の番号のままで、ビルド id（content の Lua のハッシュ）で見分ける。
- GUI からは `require "hummer_age_of_mobility::/core/core.lua"` の `VERSION`（文字列）と `BUILD` で読める。
- `luajit tools/generate.lua --check` は、`mod.json` の revision が版と合わないとき、`version.lua` の書式が違うとき（終了コード 2）、`CHANGELOG.md` の一番新しい版の節が `version.lua` と違うとき（手で版を上げた）に止まる。

### どの部分を上げるか

| 上げる所 | いつ |
|---|---|
| PATCH | 不具合の修正、文の直し。数値やセーブの中身は変えない |
| MINOR | 機能の追加、数値の調整。1.0.0 より前は、セーブに残すものの形を変えるのもここ |
| MAJOR | 1.0.0 以降、セーブの互換を崩すとき（既存のセーブを読めない、外すときの手順が変わる） |

## CHANGELOG.md

英語、[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) の形。変更は `## [Unreleased]` の下に `### Added` / `### Changed` / `### Fixed` / `### Removed` の見出しで書きためる。書くのは変更を master に取り込むときのメンテナー（機能の枝ごとに同じ見出しの下へ足すとマージのたびにぶつかり、`tools/commit_feature.sh` は自分の行だけを入れる仕組みを持たないため）。release のときに `tools/release.py` が `## [Unreleased]` を `## [X.Y.Z] - YYYY-MM-DD` にし、その上に空の `## [Unreleased]` を作る。その版の節がそのまま GitHub の release の本文になる。

公開するリポジトリに入る文なので、内部のツール・手元のパス・人の名前は書かない（`tests/core/publish_refs_test.lua` が release の前のテストで止める）。

## 開発版と公開版の切り替え

`content/core/development.lua` の値 1 つで決まる。リポジトリでは `true`（開発版）。

- `true`: 作りかけの機能（`hidden = true` と `developing = true` の機能）が、設定を触らずに動く。設定の画面には出ない。
- `false`: 作りかけの機能は、`dev_tests` を含むどの設定でも動かず、設定・AoM ウィンドウ・建設メニューに出ない。公開する木は必ずこちら。

公開のとき（作業用の master で。公開のリポジトリの木は作業用の master と一致させるので、切り替えも作業用でコミットする）:

1. 木を切り出す前に、`content/core/development.lua` を `return false` にし、`luajit tools/generate.lua`、`luajit tests/run.lua --release` を通してコミットする。`--release` は、値が `true` のままなら最初の 1 件で不合格になって止まる（ふだんの `luajit tests/run.lua` は、どちらの値でも通る）。
2. 下の手順で release する。`tools/package.py`・`tools/release.py`・`tools/stage.py` は、どれも `--release` 付きのテストを通すので（`release.py --github-only` は値だけを見る）、`true` のままでは zip もアップロード用のコピーも作らずに止まる。
3. release のコミットを作業用へ写し、木の一致を確認したあと、作業用の master で `return true` に戻し、`luajit tools/generate.lua`、テスト、コミット。

作りかけの機能を公開するとき: その機能のファイルから `hidden = true` と `developing = true` の 2 行を一緒に外す（`developing` だけを外すと、開発版でも動かなくなる）。設定に出るので、初期設定（`defaultEnabled`。作りかけの間に、公開してからの値を書いておいてよい）を決め、`M.META.features`（`tools/generate.lua`）と `docs/modio_description.md` に行を足し、`CHANGELOG.md` の Unreleased（要れば README 2 つにも）に書き、`luajit tools/generate.lua`。`M.META.features` に行を足すと、MOD の説明の訳（`mod_desc`）が 11 言語とも古い扱いになり、全文が英語に戻る（テストは通る）。`luajit tools/generate.lua --stale` で見て、訳にも同じ行を足す（設定の説明の訳から改行を外せばよい）。`development.lua` の値は、この作業では変えない。

作りかけの機能がある間の注意:

- 公開するときまで、`CHANGELOG.md` の Unreleased にも、README・`docs/modio_description.md` にも書かない（機能の id と名前が載ると `tests/core/development_test.lua` が落ちる。言い換えた文は見つけられない）。
- 切り替えが自動で効くのは、機能の表（`content/features/index.lua`）を通って動く部分だけ。表を通らない入口（建設ツールの `.res`、`.con`、`mod.script.lua` からの直の呼び出し、レシピの置き換えなど）には、`registry.withheld(機能)` なら何もしない守りを自分で書き、`T.released` で公開版の動きをテストする。機能を公開するときに、その守りは外す。
- `F.strings`（`strings.json` に入る文）と、設定の名前・説明は、開発版の `strings.json` にだけ書き出される。値を `false` にして `luajit tools/generate.lua` を通すと消える。訳のファイル（`content/translations/`）と `F.runtimeStrings` は、どちらの版でも同じ。
- 作りかけの機能が、建物など、セーブに残るものを足すときは、値が `false` の間は、それのあるセーブを開かない（読み込みのときに作るモデルが無く、名前と説明も無い）。公開した機能のものは、どちらの値でも開ける。

## release の手順

前提: 作業ツリーがコミット済み、release する枝（master。`--branch` で変更）を checkout している、`luajit` がある。ほかの枝では止まる（その枝の名前が公開のリモートに push され、タグもリポジトリ全体に残るため）。

**ゲームが読んでいるフォルダ（`local/mods/` の下）では走らせない。** release はファイルを書き換え、`dist/` を作る。ゲームの起動中に MOD のフォルダが変わるとゲームが落ちることがある。release は公開のリポジトリ（作業用の履歴とは別の新しいリポジトリ。作り方は下の「公開のリポジトリ」）で行い、ゲームのフォルダへはゲームを止めてから取り込む。コミットの作者は git の設定か `GIT_AUTHOR_NAME` / `GIT_AUTHOR_EMAIL` / `GIT_COMMITTER_NAME` / `GIT_COMMITTER_EMAIL`（このツールは git の設定を何も書き換えない）。

1. 試す（何も書かない）:
   ```sh
   python3 tools/release.py minor --dry-run
   ```
   新しい版、するコマンド、release の本文が出る。
2. 出す:
   ```sh
   python3 tools/release.py patch|minor|major      # 今の版から上げる
   python3 tools/release.py 0.9.0                  # 番号の指定（最初の release はこれ）
   ```
   すること: 版と CHANGELOG を書く → `luajit tools/generate.lua` → `tools/package.py` と同じ確認（generate --check、Lua のテスト `--release`、ツールのテスト）→ 落ちたら書いたファイルを全部戻して止まる → コミット `Release vX.Y.Z` → 注釈付きタグ `vX.Y.Z` → `dist/<modId>-vX.Y.Z.zip`（zip の中身は直下にファイル。手で入れるときは `mods/hummer_age_of_mobility_1/` に展開）。
   - 新しい版は、今の版以上で、どのタグ `v*` よりも上でなければならない。今の版と同じ番号は、そのタグが無いときだけ（まだ出していない版 = 最初の release）。
   - `--date YYYY-MM-DD` で日付を指定（既定は今日）。
3. GitHub: リモート（既定 `origin`、`--remote` で変更）があり `gh` があれば、続けて
   `git push <remote> HEAD:refs/heads/<枝>`、`git push <remote> refs/tags/vX.Y.Z`、
   `gh release create vX.Y.Z <zip> --verify-tag --title "Age of Mobility Rework vX.Y.Z" --notes <その版の節>` をする。
   - リモートが無いとき、または `--local-only` のときは zip まで作って止まり、しなかったコマンドを出す。あとでリモートを作ったら、HEAD がタグの commit にある状態で（`git checkout --detach vX.Y.Z` でもよい）
     ```sh
     python3 tools/release.py --github-only [--dry-run]
     ```
     で zip を作り直し、タグの push と release だけをする（枝はふつうの `git push` で）。リモートが無ければ zip を作り直して止まる。
   - `--github-only` はテストを走らせないが、`content/core/development.lua` が `return false` でなければ、zip を作る前に止まる。
   - リモートがあって `gh` が無いときは、何も書く前に止まる。
   - コミットの前に落ちたとき（generate・テスト・コミット）は、書いたファイルを全部戻す。コミットの後にタグが作れなかったときは、出てくる `git tag -a …` を手で実行し、`--github-only` で続ける。
   - タグがあるかは手元のタグで見る。別の clone で release したなら、先に `git fetch --tags`。
4. mod.io: ゲーム内のアップロード（`python3 tools/stage.py` → MOD hub > My mods > Revalidate > Update）。変更の欄には CHANGELOG のその版の節を写す。`tools/stage.py` はアップロード済みより大きい revision を求め、revision は版から作るので、文の直しだけでも mod.io に上げるには release（patch）を切る（説明文だけの更新は `--keep-revision`）。

## 公開のリポジトリ

公開のリポジトリは、作業用のリポジトリの履歴をそのまま出さない。作業用の master の木だけを、別の新しいリポジトリの 1 コミット目にする（作業用の古い履歴・ほかの枝・タグを持ち出さないため）。release はその公開のリポジトリで行う。以下、作業用のリポジトリを `<作業用>`、公開のリポジトリのフォルダを `<公開のリポジトリ>` と書く。

### 最初の版（0.9.0 で行った手順）

1. 作業用の `content/core/development.lua` が `false` でコミットされていること（上の「開発版と公開版の切り替え」）、作業用がコミット済みであること（`git -C <作業用> status --porcelain` が空）と、出す master のハッシュを記録する。
2. 空のフォルダに master の木を出し、1 コミットにする:
   ```sh
   git -C <作業用> archive --format=tar master | tar -x -C <公開のリポジトリ>
   cd <公開のリポジトリ>
   git init -q -b master .
   git add -A
   git -c user.name=<作者> -c user.email=<作者のアドレス> commit -m "<題>"
   test "$(git rev-parse HEAD^{tree})" = "$(git -C <作業用> rev-parse master^{tree})"
   ```
   最後の行で、木のハッシュが作業用の master と一致することを確認する。
3. 作者を環境変数で決めてから、テストと release を走らせる。`release.py` は自分で `git commit` と `git tag -a` を打つので、`git -c user.name=…` は渡せない（git の設定は書き換えない）:
   ```sh
   export GIT_AUTHOR_NAME=<作者> GIT_AUTHOR_EMAIL=<作者のアドレス>
   export GIT_COMMITTER_NAME=<作者> GIT_COMMITTER_EMAIL=<作者のアドレス>
   luajit tests/run.lua --release
   python3 tools/release.py <版> --local-only --dry-run
   python3 tools/release.py <版> --local-only
   ```
   注釈付きタグの作者も `GIT_COMMITTER_*` から入る。環境変数を忘れると、Release のコミットとタグが git の設定（`user.name` / `user.email`）の名前になる。`--local-only` は必ず付ける。リモートがあると、付けないときは点検の前に push と GitHub の release まで進む。
4. 公開の前の点検（下の「公開の前の点検」）。そのあと（最初の版では SSH のリモートを足して）`git push origin master` と `python3 tools/release.py --github-only` で出す。
5. `Release vX.Y.Z` のコミットが変えたファイルを、作業用の master にも手で写す。公開のリポジトリは別の履歴なので、写さないと次の版で作業用と食い違う。変わったファイルは `git diff --name-only HEAD~1 HEAD` で見て、`git diff HEAD~1 HEAD | git -C <作業用> apply` などで写す。0.9.0 で変わったのは `CHANGELOG.md` の 2 行（`## [0.9.0] - <日付>` の見出しと、その上の空の `## [Unreleased]`）だけだった。版を上げたときは、`content/core/version.lua` と生成されるファイル（`mod.json`・`strings.json`・`content/core/build.lua`・`content/mod.script.lua`・`_metadata/modinfo.json` のうち変わったもの）も入る。写したら、作業用の `master^{tree}` と公開のリポジトリの `HEAD^{tree}` のハッシュが一致することを確認する。そのあと、作業用の `content/core/development.lua` を `true` に戻す。

### 同じ版を切り出し直すとき

公開のリポジトリを新しく作り直していて、まだそのタグも push も無いのに、作業用の CHANGELOG にもうその版の節があるとき（例: 出す前に直しが入り、作業用で直してから切り出し直す）は、`release.py` はそのままでは止まる（「the Unreleased section is empty」「already has a [X.Y.Z] section」）。切り出しの 1 コミット目だけ、`CHANGELOG.md` を版の節の前の形（中身のある `## [Unreleased]`）に戻してコミットし、`release.py` に同じ見出しの行を書かせる。日付は `--date` で前と同じにする。最後の木は作業用の master と一致する（上の 5 の確認で見る）。公開のリポジトリに `vX.Y.Z` のタグがもうあるときは、`release.py` が「tag already exists」で止まるので、この手は使えない。試したのは 0.9.0 の最初の版だけ（版を上げたあとの版で、`version.lua` と CHANGELOG の照合がどうなるかは見ていない）。

### mod.io のフォルダの名前

`tools/stage.py` は、`staging_area` の下のフォルダの名前を、走らせたリポジトリのフォルダの名前から付ける。公開のリポジトリのフォルダの名前が MOD のフォルダの名前（`hummer_age_of_mobility_1`）と違うと、`staging_area` に違う名前のフォルダができる（`mod.io_fileid.txt` が無いので、`--first-upload` なしでは `stage.py` が止まり、付けると別の MOD として上がる）。`stage.py` を走らせる前に、公開のリポジトリのフォルダを `hummer_age_of_mobility_1` という名前にしておく。違う名前で置いてしまったときは、ゲームが止まっているのを確認してから `staging_area` の中のフォルダの名前を直す（0.9.0 ではこうした。ゲームの起動中にフォルダを変えると落ちることがある）。

`staging_area` の既定の場所は、リポジトリが `local/mods/<フォルダ>` にあるときの `local/staging_area` なので、公開のリポジトリがほかの場所にあるときは `--staging-area <Steam>/userdata/<id>/3493540/local/staging_area` で指す（`--help` には出ないオプション）。

### 公開の前の点検

push の前に、公開のリポジトリで次を見る:

- 全コミットと全タグの作者・コミッターが、出す作者だけであること（`git log --all --format='%an <%ae> | %cn <%ce>' | sort -u`、タグは `git for-each-ref refs/tags --format='%(taggername) %(taggeremail)'`）。
- ref が `refs/heads/master` と `refs/tags/vX.Y.Z` だけであること（`git for-each-ref --format='%(refname)'`）。
- 届かないオブジェクトが無いこと（`git fsck --unreachable --no-reflogs` の出力が空）。push で出るのは ref から届くものだけだが、試しの残りが無い、きれいな状態から出すため。
- 全 blob（`git rev-list --all --objects` で届くもの）とコミット・タグの文、`dist/` の zip を展開した中身に、個人の情報の形が無いこと: ホームのフォルダのパス、`userdata/` の後の Steam のフォルダの数字、作者のアドレス以外のメールなど。`tests/core/publish_refs_test.lua` の中の作り物の例と、絵や音のバイトの偶然の並びは除く。見るのは形（パターン）で、個人の値を並べた一覧を、公開のリポジトリの中や点検のためのファイルに書かない（それ自体が漏れる元になるため。`publish_refs_test.lua` が読むリポジトリの外の一覧は別）。

### 2 回目以降の版（まだ試していない）

次の手順は案で、まだ試していない。公開のリポジトリは作り直さない（作り直すと GitHub の履歴・タグと食い違う）:

1. 作業用の `content/core/development.lua` を `false` にしてコミットしてから（上の「開発版と公開版の切り替え」）、公開のリポジトリで、作業用の新しい master の木で上書きする:
   ```sh
   git rm -rq .
   git -C <作業用> archive --format=tar master | tar -x -C .
   git add -A
   git -c user.name=<作者> -c user.email=<作者のアドレス> commit -m "<変更の要約>"
   test "$(git rev-parse HEAD^{tree})" = "$(git -C <作業用> rev-parse master^{tree})"
   ```
   `.gitignore` で外したもの（`dist/` など）は `git rm` で消えない。
2. 上の「最初の版」の 3〜5 と同じ（`release.py patch|minor|major` か番号の指定、点検、作業用へ写す）。

## mod.io の版の番号

ゲーム内のアップロードで作られた mod.io のファイルの `version` は `1.0` だった（同じ作者の別の MOD、revision 1 のとき）。revision から作られているのか、決まった値なのかはまだ分からない。mod.io の API でファイルの `version` と `changelog` を書き換えるには OAuth2 のトークン（書き込み権限）が要る（読むだけの API キーではできない）。合わせるなら、アップロードの後に `tools/stage.py` か別のツールで、`_metadata/mod.io_fileid.txt` の MOD の ID の最新のファイルに `version = X.Y.Z` と CHANGELOG の節を送る形になる。
