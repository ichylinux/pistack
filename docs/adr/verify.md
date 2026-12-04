---
genre: "検証と文書契約"
slug: "verify"
---

# 検証と文書契約

## ADR-001 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない

- id: ADR-001
- status: accepted
- source: github-actions-verify-失敗 D-003
- 背景: 失敗は CI で見つかったが、レビュー環境から Actions を再実行できない。
- 決定: 合格は `PISTACK_TITLE_IO_COUNT=1` のハーネス exit 0 と `./scripts/verify.sh` exit 0 の2つとする。node の版（22 系、v22.23.5）を記録する。Actions の再実行は受け入れにしない。
- 理由: 同じスクリプトを同じ node で回せば同じ結果になる。再実行できないものを合格条件にすると、確認できないまま合格と書くことになる。
- 影響: 未確認として Actions は未再実行が残る。次の push で確認する前提。

## ADR-002 手順・README・SPEC を実装の契約に追随させる

- id: ADR-002
- status: accepted
- source: ichy-mode-origin-fetch D-009
- 背景: 実装に停止条件と `.pistack/` 例外が入ったあと、SKILL.md と SPEC はその停止を書いておらず、逆のことを書いていた。
- 決定: 手順と README の停止条件の列挙、SPEC の要件・テスト計画を実装に合わせる。SPEC は版を重ね、前の版を supersede する。
- 理由: 正本が実装と違うと、次の担当が古い契約で判断する。
- 影響: 判定表と停止条件が文書の正本になる。

## ADR-003 判定語を SKILL / usage / 実装 / テストで揃え、doc テストで固定する

- id: ADR-003
- status: accepted
- source: ichy-retrospective D-011
- 背景: 実装だけが先に進み、SKILL が旧挙動を説明し続ける期間が複数回あった。子は SKILL を読んで動くので、誤った報告や誤った上書き説明につながる。
- 決定: 判定語（同一セッションの条件、`--force` の範囲、`skip` の2種、復旧手順の `session_id` の値）を SKILL と usage に書き、`grep -qF` の doc テストで固定する。SKILL が引用する stderr 文言がスクリプトに実在することも突き合わせる。
- 理由: 文字列契約なら、doc だけが先に変わる drift を `./scripts/verify.sh` で検出できる。
- 影響: 文言を変えるたびに doc テストも直す必要がある。契約はセッションファイルではなく SKILL / usage にだけ置く。

## ADR-004 恒久契約はセッション配下に置かず、verify はセッション非依存で green にする

- id: ADR-004
- status: accepted
- source: ichy-retrospective D-012
- 背景: doc テストがセッション配下の SPEC を必須にしたため、セッションが cleanup で消えると `verify` が赤になる経路が生まれた。リポジトリは解決済みセッションを削除してコミットする運用である。
- 決定: 文字列契約は SKILL / usage / README にだけ置く。テストの fixture が要るときは `mktemp -d` の下に作る。`.pistack` を持たない複製で `./scripts/verify.sh` を丸ごと走らせる回帰テストを置き、再帰は環境変数で止める。テストは実リポジトリの `.pistack/` を対象にしない。
- 理由: `verify` はリポジトリの状態（セッションの有無）に依存せず green であるべきで、依存は CI を不意に赤くする。
- 影響: `verify` の所要時間が約2倍になる（実測 61s → 118s）。CI 時間が問題になったら複製で走らせる対象を狭めるか、静的なガードに置き換える。

## ADR-005 遷移の観測は文書の文言と doc テストで固定し、判定実装を足さない

- id: ADR-005
- status: accepted
- source: retro後のcleanup D-004 ループ後の振り返り D-004
- 背景: ループ出口の retro や cleanup をスクリプトの判定に足すと、依頼の範囲を越えて観測が文書契約から外れる。
- 決定: 変えるファイルは `skills/ichy-mode/SKILL.md`、README のセッションの流れ、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-readme-session-flow.sh` に限る。cleanup のスクリプト、`dispatch.sh`、`HOSTS.md` は変えない。遷移の観測は節と図の文言をテストが固定し、スクリプトの判定は足さない。断言を消して緩めない。
- 理由: 観測点を文書の文言に保てば、実装の判定を増やさずに遷移を固定できる。
- 影響: 差分は技能文書・図・文書テストだけになる。既存の削除条件の行は維持し、矛盾していた複製だけを同じ続きに書き換える。

## ADR-006 手順を消すときは doc テストの期待も一緒に直す

- id: ADR-006
- status: accepted
- source: 旧形式レポートのリネーム手順を残さない D-004
- 背景: `test/tooling/test-docs-pistack.sh` は `pdir=.pistack/sessions` が文書にあることを要求していた。この文字列は手順そのものである。
- 決定: その要求を外す。
- 理由: 手順を消したのに、手順の存在を要求するテストを残すと矛盾する。
- 影響: 手順を消す変更は、必ずドキュメントテストの期待も一緒に直す。

