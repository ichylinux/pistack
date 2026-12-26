---
title: "ichy-adr の変更を常にコミットする"
number: 002
date: 2026-12-26
reviewer: "agent"
target: "git diff（未コミット）と 001-SPEC"
scope: "shared/hosts.md, skills/ichy-adr/SKILL.md, skills/ichy-mode/SKILL.md, test/ 5件, SPEC"
severity: { critical: 0, high: 1, medium: 2 }
status: superseded
supersedes: []
fix_model: "openrouter/deepseek/deepseek-v4.1-flash-1214"
---

# REVIEW: ichy-adr の変更を常にコミットする

## 対象と範囲

- 対象: `git diff` の未コミット差分（8ファイル）と `.pistack/sessions/2026-12-26-ichy-adr-の変更を常にコミットする-001-SPEC.md`
- 範囲外: なし
- 参照した根拠: `skills/ichy-adr/SKILL.md`、`skills/ichy-mode/SKILL.md`、`skills/ichy-mode/scripts/session-commit.sh`、一時リポジトリでの git の実行

## 要約

判定: 要修正。手順10のコミットコマンドは、未追跡の RETRO を削除した通常経路で失敗する。
ほかに ignore 対象の扱いと、ichy-mode の文の矛盾がある。

## 指摘事項

### R-001 [high] 手順10の `git add` は、未追跡の RETRO を削除すると失敗し、何もコミットされない
- 観点: correctness
- 場所: skills/ichy-adr/SKILL.md:173-177
- 問題: 対象に「削除した RETRO もコミットに含める」とあり、対象パス全部を `git --literal-pathspecs add -A -- <対象パス...>` と `commit -- <対象パス...>` に渡す。作業ツリーにも index にも無いパス（未追跡のまま削除した RETRO）を除く規則が無い。
- 失敗シナリオ: `resolved` で、retro が作った RETRO（未コミット）を、cleanup 後に ichy-adr が評価して削除する（skills/ichy-mode/SKILL.md:31 の乖離の経路）。手順10の `git add` が `fatal: pathspec ... did not match any files`（rc=128）で全体を中断し、ADR とタスクメモがコミットされず作業ツリーに残る。単独の `ADRにまとめる` でも、未コミットの RETRO が1件混ざれば同じ。
- 根拠: 一時リポジトリで実行して rc=128 を確認した。ADR ファイルもステージされなかった。session-commit.sh はこの場合を `continue` で除いている。
- 修正案: 対象パスのうち、作業ツリーにも index にも HEAD にも無いものを除く。index と作業ツリーに無くステージ済みの削除は `add` に渡さず `commit` にだけ渡す。残りに差分が無ければコミットしない（現状の「差分が無いとき」の判定方法も `git diff --cached --quiet` で書く）。
- 確認方法: 文書契約テストに除外規則を加える。加えて一時リポジトリで、未追跡の RETRO を削除した状態に手順のコマンド列を流して exit 0 になることを確認する。
- 状態: fixed

### R-002 [medium] `.pistack/` を ignore しているプロジェクトでは、手順10が毎回失敗する
- 観点: edge-cases
- 場所: skills/ichy-adr/SKILL.md:171-180
- 問題: 対象はすべて `.pistack/` 配下になりうるが、ignore されたパスの除外が無い。ichy-mode 側は残りのフェーズの ASK に `git check-ignore` の扱いがある（skills/ichy-mode/SKILL.md:50）。
- 失敗シナリオ: 利用者のリポジトリで `.pistack/` が ignore されている。`git add -A -- .pistack/adr/README.md` が `The following paths are ignored`（rc=1）で失敗し、翻訳版が ignore 外にあってもコミットされず、毎回 `未解決` になる。
- 根拠: 一時リポジトリで rc=1 を確認した。cleanup は git 管理下かを条件にしないので、ignore 運用は想定内である。
- 修正案: 追跡されていないパスで `git check-ignore -q` が exit 0 のものは対象から外し、そのことを `未解決` か報告に書く。
- 確認方法: 文書契約テストに `check-ignore` の規則を加える。
- 状態: fixed

### R-003 [medium] 「PdM のコミットは1依頼につきこの1つだけ」が、ichy-adr のコミットと矛盾する
- 観点: consistency
- 場所: skills/ichy-mode/SKILL.md:43
- 問題: 同じ段落で「`ichy-adr` は PdM がインラインで実行し、自身の変更を1コミットする」と書いた直後に「PdM のコミットは、1依頼につきこの1つだけである」と書いている。`pr` 以外でも PdM は2回コミットする。
- 失敗シナリオ: `resolved` で RETRO が ADR と乖離し、PdM が ichy-adr のコミットをしたあと、この文に従って「1つは済んだ」と判断しセッション完了のコミットを省く。または逆に ichy-adr の手順10を省く。
- 根拠: skills/ichy-mode/SKILL.md:43。ichy-adr は子ではなく PdM のプロセスで動く（同:31,33）。
- 修正案: 「`ichy-adr` の手順10を除き、PdM のコミットは、1依頼につきこの1つだけである」にする。対応するテストの断言を足す。
- 確認方法: `./scripts/verify.sh test/ichy-mode/test-session-cleanup.sh`
- 状態: fixed

## テスト / UAT

- 既存の自動テスト: 部分的（文言の契約テストだけで、手順10のコマンドは実行されない。R-001 はすり抜けた）
- 追加すべき自動テスト: integration。R-001、R-002 の条件を一時リポジトリで再現し、手順のコマンド列が成功すること。文書のコマンドだけで表せない場合は契約テストで除外規則を固定する。
- 自動化できない残余と理由: なし
- 合格条件: 上記と関連テストの成功

## 良い点

- パスを限定した literal pathspec と `--no-verify` 禁止が、session-commit の規約と揃っている。
- ichy-mode、hosts.md、テストの `ADR` 成果物の扱いが一貫して移されている。

## 未確認・前提

- `pr` モードの実プッシュと PR 作成は実行していない。
- 実行したテスト: ichy-adr 一式と変更した関連テストは成功（15/110）。残りは実行していない。

## 次のアクション

- R-001、R-002、R-003 を ichy-fix で直す。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-26 R-001: 手順10に、作業ツリーにも index にも HEAD にも無いパス（未追跡のまま削除した RETRO など）を対象から除く規則、index と作業ツリーに無く HEAD にあるステージ済みの削除は `git add` に渡さず `git commit` にだけ渡す規則、および対象ごとの `git --literal-pathspecs diff --cached --quiet` による差分判定を追記した。検証: `./scripts/verify.sh test/ichy-adr/test-skill-doc.sh test/ichy-mode/test-session-cleanup.sh test/ichy-mode/test-numbered-choices.sh test/ichy-mode/test-pdm-self-step.sh test/tooling/test-commit-mode.sh test/tooling/test-hosts-doc.sh` が成功（6 of 110、残りは CI で全件実行）。一時リポジトリで未追跡の RETRO を削除した状態とステージ済みの削除を再現し、手順のコマンド列が exit 0 になることを確認した。触ったファイル: `skills/ichy-adr/SKILL.md`、`test/ichy-adr/test-skill-doc.sh`
- 2026-12-26 R-002: 手順10に、追跡されていないパスで `git check-ignore -q -- <パス>` が exit 0 のものを対象から外し、そのことを `未解決` に書く規則を追記した。検証: 文書契約テスト（`test/ichy-adr/test-skill-doc.sh`）が成功。一時リポジトリで `.pistack/` を ignore し、ignore 外の翻訳版だけがコミットされて exit 0 になることを確認した。触ったファイル: `skills/ichy-adr/SKILL.md`、`test/ichy-adr/test-skill-doc.sh`
- 2026-12-26 R-003: `skills/ichy-mode/SKILL.md` の文言を「`ichy-adr` の手順10を除き、PdM のコミットは、1依頼につきこの1つだけである。」に修正し、`test/ichy-mode/test-session-cleanup.sh` に断言を追加した。検証: 上記の `./scripts/verify.sh`（`test-session-cleanup.sh` を含む6件）が成功。触ったファイル: `skills/ichy-mode/SKILL.md`、`test/ichy-mode/test-session-cleanup.sh`
