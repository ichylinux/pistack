---
title: "README図を遷移図にする"
number: 002
date: 2026-12-03
reviewer: "agent"
target: "README.md の「## セッションの流れ」、test/tooling/test-readme-session-flow.sh、.pistack/sessions/2026-12-03-readme図を遷移図にする-001-SPEC.md（status: implemented）"
scope: "ブランチ cursor/readme-subagent-transitions-06d8 の origin/main との未コミット差分と、今回の SPEC。図は説明であり、手順の正本は skills/ichy-mode/SKILL.md。例外枝は図に書かない。判断はなし。書いてない端は現状維持。"
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: ok
supersedes: []
---

# REVIEW: README図を遷移図にする

## 対象と範囲

- 対象: `README.md` の「## セッションの流れ」（:157-191）、`test/tooling/test-readme-session-flow.sh`、`.pistack/sessions/2026-12-03-readme図を遷移図にする-001-SPEC.md`（status: implemented）。基準は `origin/main`。差分は README のこの節と、そのテストだけである。
- 範囲外: `skills/`、`scripts/`、`extensions/`、他の README 節、他のテスト。`git status --short` と `git diff origin/main` にそれらへの変更は無い。前の SPEC `2026-12-03-readmeセッションワークフロー図-001-SPEC.md` は status: implemented のまま読んで、今回の差分は触っていない。
- 参照した根拠: `skills/ichy-mode/SKILL.md` の手順（:97-107）と「標準パターン」（:194-206、:209）。SPEC の FR-002 から FR-005、やらないこと（:33-42）、前提（:113-122）。

## 要約

図の7依頼は、標準パターンの「動かす順序」にあるサブエージェント列と一致する。例外枝は図に無く、手順のファイルは変わっていない。
判定テストはリード、見出し、スキル一覧、FR-005 の行集合、自分のパスと実行ビットを固定する。実ツリーは exit 0。崩したコピーは exit 1。
判定: OK。

## 指摘事項

なし

## テスト / UAT

- 既存の自動テスト: 足りる。`test/tooling/test-readme-session-flow.sh` が AC-001 から AC-006 を見ている。フェンスはファイル全体で1つ（:23-24）、最初の非空行は `stateDiagram-v2`（:33-34）、位置は「## セッションの流れ」の中でスキル一覧の外（:36-57）、`## ` の順（:59-68）、スキル一覧の `### `（:70-83）、リードは FR-002 の1段落（:85-93）、ブロックの非空行は前後の空白を除いた集合で FR-005 と一致（:95-131）、自分の相対パスと実行ビット（:16-21）。実ファイルは `755`。`bash -n` と `bash test/tooling/test-readme-session-flow.sh` は exit 0（`test-readme-session-flow: OK`）。
- 追加すべき自動テスト: なし。受け入れは行集合とリードと見出しであり、それらはこの integration で落ちる。
- 自動化できない残余と理由: なし。描画の目視は SPEC の NFR-002 が受け入れにしない。遷移の有無は行の集合で判定できる。
- 手動で確認する場合の手順: なし。
- 合格条件: 現行の `bash test/tooling/test-readme-session-flow.sh` が exit 0。`/tmp/rv` へ README とテストだけを複製し、「仕様だけ先に」の終了辺を消す、ノードに「初回実装」を足す、先頭を `flowchart TD` にする、リードの「正本」を変える、`style` 行を足す、実行ビットを外す、はいずれも exit 1。複製前の README と実ツリーの README は `cmp` で一致した。図のあとの追加段落は AC-005 が「mermaid より前」だけを言うので、このテストは見ない。現行の節にはその段落は無い。

## 良い点

- 7依頼のサブエージェント列は、ラベルを依頼種別として辿ると `skills/ichy-mode/SKILL.md:200-206` の「動かす順序」と一致する。`レビューして` は review で終わる（:169-170）。`指摘に対応して` は fix で終わり、review にも retro にも進まない（:173-174）。`レビューして直して` と `実装して` は retro のあと終了し、cleanup に進まない（:179、:184）。`セッション完了まで進める` だけが retro から cleanup に進む（:188）。`仕様だけ先に` は最初の review で終わる（:189-190）。`解決済みを掃除して` は cleanup で終わる（:171-172）。
- 出口が1つの状態だけが無ラベルである。`execute --> review1`（:181）は execute に着く3依頼がみな最初の review に進む。`review2 --> retro`（:178）は review2 に着く3依頼がみな retro に進む。`cleanup --> [*]`（:172）は cleanup に着く2依頼がみな終了する。分かれる出口には依頼種別のラベルがある。
- `ichy-review` は状態が2つで、表示名はどちらも `ichy-review` である（:164-165）。1回目と2回目で出口が違うため、1状態にまとめない理由は SPEC :111 と一致する。
- リード（`README.md:159`）は SPEC FR-002 の1段落である。正本のリンク先は `skills/ichy-mode/SKILL.md` のままである。`skills/` は差分に無い。
- mermaid 12.4.1 の状態モデルは、このブロックを状態6つ（表示名は `ichy-execute`、`ichy-review` が2つ、`ichy-fix`、`ichy-retrospective`、`ichy-cleanup`）と遷移22本として保持した。行の過不足は無かった。

## 未確認・前提

- 図に無い枝は、SPEC のやらないこと（:38）と前提（:113-122）で閉じた。序盤ゲートの中身、must-fix が残った打切、RETRO の保存失敗、ドライランと承認、最大3周は図に書かない。初回レビューの must-fix が空で fix を0回にして retro へ進む成功経路（`skills/ichy-mode/SKILL.md:100`、:202-204）も図には無い。標準パターンの「動かす順序」は fix を含む1列であり、この省略は例外枝を図に書かない依頼に沿う。手順の正本は変えていない。
- `仕様だけ先に` の終端は、別依頼への ASK と SPEC のパスの引き継ぎ（`skills/ichy-mode/SKILL.md:205`）をノードにしない。SPEC :37 がパスと ASK の有無をノードにしないと閉じている。
- 前の SPEC `2026-12-03-readmeセッションワークフロー図-001-SPEC.md` は flowchart を要求したまま status: implemented である。今回の SPEC :17 と :41 はそれを supersede せず、status も変えない。このファイルは変えていない。
- `./scripts/verify.sh` と `bash test/tooling/test-docs-pistack.sh` は再実行していない。SPEC の NFR-002 はスイート全体の exit 0 を受け入れに含めない。
- ピクセル描画は見ていない。SPEC が目視を受け入れにしない。上記の状態モデルは、描画前の関係一覧である。
- `skills/ichy-fix/SKILL.md` と `skills/ichy-execute/SKILL.md` の全文は対象にしていない。fix の回数と、仕様だけの execute は `skills/ichy-mode/SKILL.md` の標準パターンで足りる。
- `list-open-sessions.sh` の未完了は、この SPEC の `spec-pending` だけだった。他の未完了セッションは無い。

## 次のアクション

- なし。

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
