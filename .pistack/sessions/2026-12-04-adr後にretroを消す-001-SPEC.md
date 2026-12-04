---
title: "adr後にRETROを消す"
slug: "adr後にretroを消す"
number: 001
date: 2026-12-04
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: adr後にRETROを消す

## 1. 目的と背景

- 解決する問題: `ichy-adr` は RETRO の決定を `docs/adr` の正典へ写したあとも、写し終えた RETRO を残す。正典へ入れ終えた振り返りファイルは、写し終えた時点で `ichy-adr` が消す。
- なぜ今か: 現状の `skills/ichy-adr/SKILL.md` は「RETRO は消さない」「It does not delete RETROs」「SPEC / REVIEW / ASK / RETRO の削除」「RETRO を消すのは ichy-cleanup であり、このスキルは消さない」と書く。削除の主体を `ichy-adr` に変える。
- 参照した根拠: `skills/ichy-adr/SKILL.md`、`skills/ichy-adr/scripts/apply-adr.sh`（`- source:` と fail-closed）、`skills/ichy-adr/scripts/parse-retro.sh`、`skills/ichy-adr/scripts/list-retros.sh`、`docs/adr/adr.md` の ADR-007、`test/ichy-adr/test-skill-doc.sh`、`README.md` の `### ichy-adr`。

## 2. ユーザーとユースケース

- 主な利用者: RETRO を正典の ADR にまとめる人。
- 代表的なユースケース:
  1. パスを渡さず `ichy-adr` を実行し、決定がすべて正典へ書けた RETRO だけが作業ツリーから消える。書けなかったファイルと、列挙に入らないファイルは残る。
  2. RETRO のパスを渡して実行し、そのファイルの決定がすべて正典へ書けたときだけ、そのファイルが消える。渡していない RETRO は残る。

## 3. スコープ

### やること

- `skills/ichy-adr/SKILL.md` を、正典へ写し終えた RETRO だけを `ichy-adr` が消す手順に変える。
- その削除を実行する `skills/ichy-adr/scripts/delete-retro.sh` を足す。
- `test/ichy-adr/` の契約テストで、成功時に消えること、失敗時と対象外が残ること、技能文書がその手順を書くことを見る。
- `README.md` の `### ichy-adr` に、成功後に RETRO を消すことを1文足す。

### やらないこと

- `ichy-mode` の役割、`skills/ichy-mode/SKILL.md` の削除範囲、`test/ichy-mode/test-session-cleanup.sh` が要求する「RETRO は残す」を変えること。
- `ichy-cleanup` に `.pistack/retrospecives/` の探索や削除を足すこと。cleanup が RETRO を消す、と書くこと。
- `ichy-retrospective` に SPEC / REVIEW / ASK / RETRO の削除を足すこと。セッションファイルの削除主体を cleanup 以外に変えること。
- `dispatch.sh`、`agents`、`shared/hosts.md`、`link.sh`、スキル数を変えること。
- `retrospecives` ディレクトリ自体を消すこと。`git rm` を使うこと。
- リポジトリの実在する `.pistack/retrospecives/` と `docs/adr` を、実装の試しで消したり、実データの ADR を書いたりすること。`docs/adr` の正典を手で書き換えること。
- `SKILL.md` にホスト呼び出し記法を書くこと。ソースに `Q-###` と `R-###` を残すこと。

## 4. 要件

### 機能要件

- [x] FR-001: ある RETRO を消してよいのは、そのファイルの決定がすべて正典へ書けたときだけである。機械判定は次のすべてを満たすこと。`parse-retro.sh` が exit 0 で決定 id を1件以上返す。フロントマターの `slug` が空でない。各 id について、正典のジャンルファイル（フラットな `<genre>.md` と、分割後の `<genre>/<part>.md`）に `- source:` の値が `<slug> <id>` と一致する行がある。索引 `README.md` の行は根拠にしない。
- [x] FR-002: 次のときはそのファイルを消さない。決定節が無い、フィールドが複数行、id が重複、symlink、決定が0件、`slug` が無い、いずれかの決定の source が欠ける、今回の `apply-adr.sh` が失敗して source が揃わない。`0 retros`（振り返りディレクトリが無い、または列挙が0件）では何も消さない。ディレクトリは作らない。
- [x] FR-003: 入力に入っていない RETRO は消さない。パスを渡された実行は、そのファイルが成功したときだけそのファイルを消す。パスが無い実行は、`list-retros.sh` が列挙できたファイルのうち、成功した各ファイルだけを消す。名前が `YYYY-MM-DD-<slug>-RETRO.md` でないファイルは列挙に入らないので残す。列挙が失敗したとき（対象ディレクトリや、名前が一致するファイルが symlink のときを含む）は何も消さない。
- [x] FR-004: `retrospecives` ディレクトリ自体は消さない。削除は作業ツリーの `rm` であり、`git rm` はしない。追跡済みファイルを消したあとの差分は、ステージされていない削除である。
- [x] FR-005: 技能文書は手順7として、写し終えた RETRO だけを `delete-retro.sh` で消すと書く。今回の apply が1つでも失敗したファイルは成功ではないので渡さない。パスを渡された実行と、パスが無い実行の呼び方を書く。`It does not delete RETROs`、`RETRO は消さない。`、`RETRO を消すのは ichy-cleanup`、`SPEC / REVIEW / ASK / RETRO の削除` は残さない。`ichy-cleanup` が `.pistack/retrospecives/` を探索も削除もしない、と書く。ホスト呼び出し記法は書かない。
- [x] FR-006: 今回 apply が失敗したファイルが列挙に含まれるときは、引数なしの `delete-retro.sh` を使わない。引数なしは、列挙が成功し、かつ今回の apply 失敗が列挙に残っていないときだけ使う。引数なしは source が揃った列挙ファイルだけを消し、揃わないファイルは残す。

### 非機能要件

- [x] NFR-001: 契約テストは一時ディレクトリだけで行い、リポジトリの `.pistack/retrospecives/` と `docs/adr` を読み書きしない。
- [x] NFR-002: `skills/ichy-adr/SKILL.md` と `skills/ichy-adr/scripts/*.sh` に、セッションの中でしか辿れない `Q-###` と `R-###` を残さない。スクリプトは Bash 3.2 で動く（`scripts/verify.sh` が禁じるパラメータ展開を使わない）。
- [x] NFR-003: `dispatch.sh`、`agents`、`shared/hosts.md`、`link.sh`、`skills/ichy-mode/SKILL.md`、`skills/ichy-cleanup/`、`skills/ichy-retrospective/` は変えない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `bash test/ichy-adr/test-delete-retro.sh` が exit 0 になる。一時ディレクトリで、全決定の source がジャンルファイル（分割 part を含む）にある RETRO は `delete-retro.sh` のあと存在せず、振り返りディレクトリと正典ディレクトリは残る。パスを渡した実行は、成功したそのファイルだけを消し、source が揃っていても渡していない隣の RETRO は残す。
- [x] AC-002: 同じテストが、次を残すことを確認して exit 0 になる。parse 失敗（決定節が無い、id 重複）、symlink、決定が0件、slug が無い、apply が失敗して source が欠ける、索引だけに source がある、source の slug が違う、名前が列挙パターンでないファイル、別ディレクトリの RETRO、列挙が symlink で失敗したときの成功候補、`0 retros`。最後の1件を消してもディレクトリは残る。追跡済みファイルの削除は `git status --short` がステージされていない削除であり、`git diff --cached` は空である。`delete-retro.sh` の本文に `git` は無い。
- [x] AC-003: `bash test/ichy-adr/test-skill-doc.sh` が exit 0 になる。`skills/ichy-adr/SKILL.md` に FR-005 の手順がある。README の `### ichy-adr` に、決定がすべて正典へ書けた RETRO を消す1文がある。
- [x] AC-004: `./scripts/verify.sh` が exit 0 になる。このプロセスは `CURSOR_AGENT` があるとホストを cursor と判定し、範囲外の `test/ichy-setup/test-ichy-models.sh` が落ちうる。そのときは `env -u CURSOR_AGENT ./scripts/verify.sh` を使い、落ちた理由を実装メモに書く。

## 6. 設計方針

- 変更するファイル / モジュール: `skills/ichy-adr/SKILL.md`、`skills/ichy-adr/scripts/delete-retro.sh`（新規）、`skills/ichy-adr/scripts/common.sh`（フロントマターの `slug` を読む関数だけ）、`test/ichy-adr/test-delete-retro.sh`（新規）、`test/ichy-adr/test-skill-doc.sh`、`README.md` の `### ichy-adr` の段落、この SPEC。
- 既存パターンとの整合: パス検査は `adr_require_path` と `adr_require_regular_file`。列挙は `list-retros.sh`。決定 id は `parse-retro.sh`。正典の拒否（symlink、ジャンルパスの曖昧さ）は `list-genres.sh` を関所にする。source 行の形は `apply-adr.sh` が書く `- source: %s`。削除は `cleanup-reviews.sh` と同じく `rm` のみ。テストは一時ディレクトリと `grep -qF`。
- データ・API・権限: `delete-retro.sh --docs <dir> [--dir <retros>] [retro.md]`。`--docs` は必須。パスがあるときはそのファイルだけを見て `--dir` は選別に使わない。パスが無いときは `--dir`、無ければ `<cwd>/.pistack/retrospecives`。stdout は `deleted: <絶対パス>` と `kept: <絶対パス>`。パス指定で消したときは exit 0、残せたときは exit 1。引数なしで列挙が0件、または列挙できたファイルをすべて消したときは exit 0。1件でも残したときと、列挙か正典の検査が失敗したときは exit 1。引数誤りは exit 2。
- 代替案と却下理由: エージェントが `rm` するだけにする案は、失敗時に消さないことを契約テストで見られないので却下した。`apply-adr.sh` の成功のたびに消す案は、1つの RETRO の決定が複数ジャンルに分かれるため、全部が書けたことをその場で判定できないので却下した。索引の source を根拠にする案は、索引が決定の本文を持たないので却下した。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | integration | 一時ディレクトリで全決定を `apply-adr.sh` し、1件は分割 part に置いてから `delete-retro.sh` にパスを渡す | exit 0。そのファイルは無く、隣の RETRO とディレクトリと正典は残る |
| AC-002 | integration | parse 失敗、symlink、apply 失敗、対象外、0件、git 追跡ファイル | 対象ファイルは残る。追跡ファイルだけ消したときは未ステージの削除。ディレクトリは残る |
| AC-003 | integration | `bash test/ichy-adr/test-skill-doc.sh` | exit 0。手順の文言があり、消さない旧文が無い |
| AC-004 | integration | `./scripts/verify.sh`（必要なら `CURSOR_AGENT` を外す） | exit 0 |

- 自動化できない残余と理由: なし。
- 手動で確認する場合の操作と合格条件: なし。

## 8. 未解決の質問

- なし。`判断:` は `なし`。曖昧さは non-blocking の前提「現状維持」で閉じた。
  - 成功の機械判定は、フロントマターの `slug` と全 `D-###` がジャンルファイルの `- source:` に `<slug> <id>` で揃っていること。決定が0件、slug が空、source が欠けるときは消さない。
  - 今回の `apply-adr.sh` が失敗した RETRO は手順として `delete-retro.sh` に渡さない。失敗で source が欠けたファイルは、渡しても消えない。以前から source が揃っているファイルは、渡すと消える。
  - パスが無い実行で、今回の apply 失敗が列挙に含まれるときは引数なしを使わず、成功したファイルのパスだけを渡す。引数なしは、列挙の失敗時は何も消さず、成功時は source が揃ったファイルだけを消す。
  - パスと `--dir` を同時に渡したときはパスだけを対象にする。
  - 明示パスは `list-retros.sh` のファイル名パターンを要求しない。パターン外は引数なしの列挙に入らない。
  - 索引 `README.md` は source の根拠にしない。分割 part は根拠にする。
  - `ichy-mode`、`ichy-cleanup`、`ichy-retrospective`、起動経路、配布は変えない。

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: `skills/ichy-adr/SKILL.md`、`skills/ichy-adr/scripts/delete-retro.sh`（新規）、`skills/ichy-adr/scripts/common.sh`（`front_slug` のみ）、`test/ichy-adr/test-delete-retro.sh`（新規）、`test/ichy-adr/test-skill-doc.sh`、`README.md` の `### ichy-adr`、この SPEC。
- 検証コマンドと結果: `bash test/ichy-adr/test-delete-retro.sh` は exit 0。`bash test/ichy-adr/test-skill-doc.sh` は exit 0。`./scripts/verify.sh` は exit 1。このプロセスは `CURSOR_AGENT` があるとホストを cursor と判定し、範囲外の `test/ichy-setup/test-ichy-models.sh` が `techlead records inherit (missing: techlead_model=inherit)` で落ちた。`skills/ichy-setup` は変更していない。`env -u CURSOR_AGENT ./scripts/verify.sh` は exit 0（`verify: all checks passed`。`test-delete-retro: OK`、`test-skill-doc: OK`、`test-session-cleanup: OK` を含む）。
- 残課題: なし。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-04 | 001 | 初版 |
| 2026-12-04 | 001 | 受け入れ基準を確認し、status を implemented にした |
