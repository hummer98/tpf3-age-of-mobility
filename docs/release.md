# 版の番号と release の手順

## 版の番号

- 置き場所は `content/core/version.lua` の1か所（`return "0.9.0"`）。書式は semver の `MAJOR.MINOR.PATCH`（先頭の 0 なし、接尾辞なし、MINOR と PATCH は 99 まで）。
- 手で書き換えない。`tools/release.py` が上げる。
- `mod.json` の `revision`（整数）は `tools/generate.lua` が版から作る: `MAJOR * 10000 + MINOR * 100 + PATCH`（0.9.0 → 900、1.2.3 → 10203）。版の順に増えるので、`tools/stage.py` の「アップロード済みより大きい revision」の確かめと合う。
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

公開するリポジトリに入る文なので、内部の道具・手元のパス・人の名前は書かない（`tests/core/publish_refs_test.lua` が release の前のテストで止める）。

## release の手順

前提: 作業ツリーがコミット済み、release する枝（master。`--branch` で変更）を checkout している、`luajit` がある。ほかの枝では止まる（その枝の名前が公開のリモートに push され、タグもリポジトリ全体に残るため）。

**ゲームが読んでいるフォルダ（`local/mods/` の下）では走らせない。** release はファイルを書き換え、`dist/` を作る。ゲームの起動中に MOD のフォルダが変わるとゲームが落ちることがある。release は master を checkout した別の clone（公開用のリポジトリ）で行い、ゲームのフォルダへはゲームを止めてから取り込む。コミットの作者は git の設定か `GIT_AUTHOR_NAME` / `GIT_AUTHOR_EMAIL` / `GIT_COMMITTER_NAME` / `GIT_COMMITTER_EMAIL`（この道具は何も設定しない）。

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
   すること: 版と CHANGELOG を書く → `luajit tools/generate.lua` → `tools/package.py` と同じ確かめ（generate --check、Lua のテスト、道具のテスト）→ 落ちたら書いたファイルを全部戻して止まる → コミット `Release vX.Y.Z` → 注釈付きタグ `vX.Y.Z` → `dist/<modId>-vX.Y.Z.zip`（zip の中身は直下にファイル。手で入れるときは `mods/hummer_age_of_mobility_1/` に展開）。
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
   - リモートがあって `gh` が無いときは、何も書く前に止まる。
   - コミットの前に落ちたとき（generate・テスト・コミット）は、書いたファイルを全部戻す。コミットの後にタグが作れなかったときは、出てくる `git tag -a …` を手で実行し、`--github-only` で続ける。
   - タグがあるかは手元のタグで見る。別の clone で release したなら、先に `git fetch --tags`。
4. mod.io: ゲーム内のアップロード（`python3 tools/stage.py` → MOD hub > My mods > Revalidate > Update）。変更の欄には CHANGELOG のその版の節を写す。`tools/stage.py` はアップロード済みより大きい revision を求め、revision は版から作るので、文の直しだけでも mod.io に上げるには release（patch）を切る（説明文だけの更新は `--keep-revision`）。

## mod.io の版の番号

ゲーム内のアップロードで作られた mod.io のファイルの `version` は `1.0` だった（同じ作者の別の MOD、revision 1 のとき）。revision から作られているのか、決まった値なのかはまだ分からない。mod.io の API でファイルの `version` と `changelog` を書き換えるには OAuth2 のトークン（書き込み権限）が要る（読むだけの API キーではできない）。合わせるなら、アップロードの後に `tools/stage.py` か別の道具で、`_metadata/mod.io_fileid.txt` の MOD の ID の最新のファイルに `version = X.Y.Z` と CHANGELOG の節を送る形になる。
