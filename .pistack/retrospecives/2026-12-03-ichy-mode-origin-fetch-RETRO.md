---
title: "ichy-mode origin fetch"
slug: "ichy-mode-origin-fetch"
session_date: 2026-12-03
date: 2026-12-03
session_id: "ichy-mode-origin-fetch/2026-12-03/2"
status: draft
---

# RETRO: ichy-mode origin fetch

## 対象セッション

- slug: ichy-mode-origin-fetch
- セッション開始日: 2026-12-03

## 決定と理由

### D-001 起動時に fetch し、origin/HEAD の既定ブランチへ作業ツリーを合わせる

- 背景: 子を動かす前の作業ツリーが origin の既定ブランチの先端と違うことがあり、古いソースで判断していた。
- 決定: `git fetch origin` のあと、既定ブランチ（origin/HEAD）に作業ツリーを合わせる。取得は未完了セッション判定・序盤ゲート・子の起動より前で、再開でも新規でも必ず行う。ワーカーは自分では取得しない。3ホスト共通の手順とし、ホスト差分にはしない。
- 理由: 中央の最新を取り込んで古いソースで判断しないこと、後で non-fast-forward で詰まらないことが取得の意図である（ASK Q-001 の回答 C）。
- 影響: `skills/ichy-mode/scripts/` に決定論的な取得スクリプトを置き、SKILL.md の手順・README の ichy-mode 節・回帰テストで固定する。`dispatch.sh` は変えない。

### D-002 取得に失敗したら止め、子を起動しない

- 背景: 失敗時に続行すると、古いソースで子が動く。
- 決定: origin が無い、git リポジトリでない、ネットワークが失敗したときは exit 1 で止める。
- 理由: ASK Q-002 の回答 A。取得は前提であり、満たせないまま作業を始めない。
- 影響: 失敗は stderr 1行の固定文字列。作業ツリーと ref は動かさない。

### D-003 合わせられないときは止め、作業ツリーを動かさない

- 背景: 既定ブランチへの checkout は、未コミットの変更やローカルコミットを捨てうる。
- 決定: 未コミット（ステージ済み・追跡ファイルの変更・`.pistack/` 外の未追跡）があるとき、またはローカルコミットがあって合わせられないときは、何も動かさず exit 1。
- 理由: ASK Q-003 の回答 A。捨てる操作を既定にしない。
- 影響: 停止条件が増えるたびに、SKILL.md と README の停止条件の列挙も更新する。

### D-004 未追跡の `.pistack/` だけは dirty 判定から外す

- 背景: `.pistack/` は無視してはならず、セッションファイルは未追跡のまま残る。取得は未完了セッション判定より前なので、セッションが1件でもあると必ず止まった。
- 決定: 未追跡のうち `.pistack/` とその配下だけを判定から外す。`.pistack/` 配下でもステージ済み・追跡ファイルの変更は止める。
- 理由: ツール自身が書くファイルで、ツール自身を止めてはならない。ASK Q-003 は「未コミットで止める」までで、ツールの生成物を止めることは書いていない。
- 影響: セッションファイルは checkout 後も残る。`.pistack/` の外の未追跡は従来どおり止める。

### D-005 先端と一致するときは dirty でも止めない

- 背景: 取り込むものが無いのに、進行中の未コミット差分だけで子を起動できない状態になっていた。
- 決定: HEAD が origin/HEAD の先端と一致するときは、未コミットでも `already-aligned` で exit 0。作業ツリーも ref も動かさない。
- 理由: 取得の意図は最新を取り込むこと。一致していれば触る理由が無い。
- 影響: 判定順を「fetch → origin/HEAD → 一致なら成功 → 未コミット → sequencer → 移動」にする。早期成功は後続のガードを通らないため、順序そのものをテストで固定する。

### D-006 無視ファイルを上書きしうるときは成功扱いにしない

- 背景: `git status --porcelain` は無視ファイルを見ないが、`git switch` は既定で無視ファイルを上書きする（`--overwrite-ignore` が既定）。上書きされると、内容はどの ref にも残らない。
- 決定: 先端のツリーが追跡されていない無視ファイルを上書きするときは、exit 1（`ignored file would be overwritten`）。`git switch` には `--no-overwrite-ignore` を渡し、`git merge --ff-only` の前にも同じ衝突検査をする。
- 理由: 成功扱いで利用者のファイルを消さない。衝突しない無視ファイルは止めない。
- 影響: 無視ファイルの衝突検査が fast-forward と checkout の両経路に入る。mtime と内容が実行前と同じことをテストで見る。

### D-007 ref は switch が成功してから進め、失敗したら戻す

- 背景: 別ブランチにいるとき、ローカル既定ブランチを `git update-ref` で先に進め、そのあと `git switch` していた。switch が失敗すると exit 1 だが ref だけ先端に残り、他の worktree の HEAD がずれた。
- 決定: 他の worktree が既定ブランチを checkout しているとき、または rebase / merge / cherry-pick の途中のときは、ref も作業ツリーも動かさず exit 1。switch が成功したときだけ ref を進め、失敗したら実行前の oid に戻す。post-checkout の失敗でも作業ツリーを戻して再実行できる状態にする。
- 理由: exit 1 のあとに副作用を残さない。「失敗したら何も変わらない」を契約にする。
- 影響: worktree 一覧と sequencer の検出が取得の前提条件になる。停止の stderr は1行の固定文字列。

### D-008 detached で先端と違うときは止める

- 背景: HEAD が detached で先端と違うとき、現在ブランチが無いので「ローカルコミットを残す」処理が働かず、既定ブランチへ checkout して exit 0 になっていた。どのブランチからも辿れないコミットは reflog だけに残る。
- 決定: detached かつ HEAD が先端と一致しないときは、何も動かさず exit 1。一致するときは `already-aligned` を維持する。
- 理由: 辿れないコミットを作らない。
- 影響: detached の扱いが停止条件に加わる。`git branch --contains` にコミットが残ることをテストで見る。

### D-009 手順・README・SPEC を実装の契約に追随させる

- 背景: 実装に停止条件と `.pistack/` 例外が入ったあと、SKILL.md と SPEC はその停止を書いておらず、逆のことを書いていた。
- 決定: 手順と README の停止条件の列挙、SPEC の要件・テスト計画を実装に合わせる。SPEC は版を重ね、前の版を supersede する。
- 理由: 正本が実装と違うと、次の担当が古い契約で判断する。
- 影響: SPEC は3版（2版が superseded、最新が implemented）、REVIEW は6本（最後は fixed）。判定表と停止条件が文書の正本になる。

## 学び・教訓

- `git status --porcelain` は無視ファイルを見ない。`git switch` は既定で無視ファイルを上書きする。安全側は「事前に衝突を検査し、`--no-overwrite-ignore` を渡す」の両方である。
- ツールが自分で書くディレクトリ（`.pistack/`）を dirty 判定から外さないと、ツールが自分自身を止める。
- ref を先に進めてから作業ツリーを動かすと、後続の失敗で ref と作業ツリーがずれる。成功が確定してから進める。
- detached HEAD はブランチ ref から辿れないコミットを作りうる。合わせる前に detached を明示的に扱う。
- 早期成功の分岐は、後続のガード（`git status` の失敗検査など）を通らない。順序を変えると別の穴になるので、順序を変異させてテストが落ちることを確かめる。
- `set -euo pipefail` + `grep -q` は SIGPIPE でフレークする。文言検査は `grep -c` や終了コードを握る形にする。
- 停止条件は列挙して契約にする。1つ足すたびに、手順・README・SPEC・テストを同じ変更で直す。

## 再利用できるパターン

- 「取得して合わせる」ツールの停止条件は、失敗・dirty・無視ファイル衝突・他 worktree・sequencer 進行中・detached の6つを列挙し、どれも「何も動かさない」を契約にする。
- ローカル origin（一時ディレクトリ + `git init` + bare リポジトリ）で integration テストを作る。実ネットワークを使わず、worktree・rebase・detached を再現できる。
- 分岐の順序を入れ替える変異、検出を落とす変異を作り、スイートが FAIL することを確認して順序を固定する。
- 版を重ねるときは、前の版を `superseded` にし、最新だけ `implemented` にする。REVIEW は `supersedes` で連ねる。

## 想定外だったこと

- 期待: 未コミット判定だけで安全。実際: 無視ファイルが成功扱いで上書きされ、内容がどの ref にも残らなかった。次回は無視ファイルの衝突を事前に検査する。
- 期待: `.pistack/` は無視されている前提でよい。実際: `verify.sh` が `.pistack` の無視を禁じており、セッションファイル1件で起動不能になった。次回はツール生成物を判定から外す。
- 期待: `update-ref` → `switch` の順で安全。実際: switch の失敗で ref だけ進み、他 worktree の HEAD がずれた。次回は成功後に進める。
- 期待: テストが全分岐を観測している。実際: `rebase-apply` / `git am` の停止は観測外で、`git revert` 途中は対象外のまま残った。次回は sequencer の種類ごとに1ケース置く。

## 次回への申し送り

- 残る穴は `git revert` 途中を `operation_in_progress` が見ない点（AC 対象外、`wontfix`）。
- 判定順は「先端一致 → dirty → sequencer → 移動」。先端一致なら何も動かさない。この順序を戻す変異でスイートが落ちることを確認済み。
- 停止の stderr は1行の固定文字列。文言を変えると `test-clarify-gate.sh` 系の契約と衝突しうる。
- SPEC は3版、REVIEW は6本。最新は `implemented` / `fixed`。
