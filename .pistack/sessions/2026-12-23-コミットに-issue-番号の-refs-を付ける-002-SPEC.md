---
title: "コミットに Issue 番号の refs を付ける"
slug: "コミットに-issue-番号の-refs-を付ける"
number: 002
date: 2026-12-23
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: コミットに Issue 番号の refs を付ける

## 1. 目的と背景

- 解決する問題: ichy-mode の依頼で GitHub Issue の番号を指定しても、対応内容のコミットに番号が残らず、Issue の画面から変更を辿れない。
- なぜ今か: 完了の1コミットは `session-commit.sh --subject` が作るが、番号を渡す手段が無い。`pr` の子にも番号の渡し方が決まっていない。
- 参照した根拠: 同じ slug の `001-ASK`、`skills/ichy-mode/SKILL.md`「セッション完了のコミット」「序盤ゲート」「フェーズへの分割」、`skills/ichy-mode/scripts/session-commit.sh`、`shared/hosts.md`「コミットとプルリクエスト」、`.pistack/adr/ichy-mode.md` ADR-041〜043、`.pistack/adr/cleanup.md` ADR-011

## 2. ユーザーとユースケース

- 主な利用者: ichy-mode に依頼するユーザ
- 代表的なユースケース:
  1. 「#65 に対応して。実装して」と依頼し、セッション完了のコミットの件名が `feat(x): 〇〇 (refs #65)` になる。
  2. 番号を打ち間違え、作業が始まる前に「見つからない」と知らされる。
  3. 途中で止まったセッションを別のエージェントセッションで再開し、番号を言い直さなくても refs が付く。

## 3. スコープ

### やること

- 番号の検証、実在確認、記録、読み出し、件名の組み立てを行うスクリプト
- `session-commit.sh` に番号を渡す引数
- ichy-mode の手順、`shared/hosts.md`、`pr` でコミットする子（ichy-execute / ichy-fix）の規則、README の説明

### やらないこと

- cleanup の削除コミット、レビュー結果、RETRO、ADR、タスクメモ、ASK だけのコミットに refs を付けること
- closes / fixes など Issue を閉じるキーワード、プルリクエストの題名や本文の変更
- 番号の指定が無い依頼で番号を聞くこと、番号を推測すること
- 別リポジトリの Issue（`owner/repo#65`）、GitHub への書き込み
- `cleanup-reviews.sh`、`commit-mode.sh` の挙動の変更、ADR の更新

## 4. 要件

### 機能要件

- [x] FR-001: 番号は `65` か `#65` の形で受ける。1以上の整数でないものは使い方の誤り（exit 2）にする。複数の番号を受け、重複は1つにする。
- [x] FR-002: 件名の末尾に ` (refs #65)` を付ける。複数なら ` (refs #65, #66)`。既に同じ末尾があれば重ねない。番号が無ければ件名を変えない。
- [x] FR-003: 実在確認は番号ごとに `found` / `not-found` / `unverified` を出す。`not-found` は、GitHub がその番号を解決できないと答えたときと、その番号がプルリクエストのときだけである。`gh` が無い、未ログイン、不通、時間切れ、GitHub のリポジトリでない、その他の失敗は `unverified` とし、理由を1行添える。
- [x] FR-004: `not-found` が1件でもあれば exit 1、それ以外は exit 0。PdM は exit 1 なら、序盤ゲート、claim の取得、子の起動より前に知らせて止まる。`unverified` では止まらず、報告に「未確認」と書く。
- [x] FR-005: 指定された番号は、その slug の ASK の `## 前提` に `- refs を付ける Issue: #65` の行として残す。ASK の `status` を問わず書け、書き直すと置き換わる。`--none` で行を消す。フェーズに分けたときは全フェーズの ASK に残す。
- [x] FR-006: 記録した番号は slug で読み出せる。ASK が無い、または行が無いときは何も出さず exit 0。行があるのに読めないときは exit 1（黙って落とさない）。
- [x] FR-007: `session-commit.sh` は `--issue <番号>`（複数可）を受け、コミットに `.pistack/` 以外の変更が入るときだけ件名に refs を付ける。`--issue` が無いときの挙動は今までと同じである。不正な番号は、何もステージせず exit 2 にする。
- [x] FR-008: 子がコミットするとき（`pr`、またはユーザがコミットを明示したとき）、PdM は `execute` と `fix` のタスク文にだけ `Issue:` の行を書き、子は実装・修正のコミットの件名をスクリプトで組み立てる。
- [x] FR-009: ichy-mode の手順に、番号を受けてからコミットするまでの流れと、再開時の読み出しを書く。

### 非機能要件

- [x] NFR-001: スクリプトは bash 3.2 で動く構文にし、GitHub へ書き込まず、`gh` の設定やログイン状態を変えない。
- [x] NFR-002: テストは偽の `gh` だけを使い、ネットワークに出ない。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [x] AC-001: `issue-refs.sh subject --subject 'feat(x): 件名' 65` が `feat(x): 件名 (refs #65)` を出す。複数、重複、既に付いている件名、番号なし、不正な番号（`0`、`abc`、`owner/repo#65`、`-1`）が FR-001 と FR-002 のとおりになる。
- [x] AC-002: 偽の `gh` が Issue の URL を返すと `found` / exit 0、「Could not resolve to an issue or pull request」を返すと `not-found` / exit 1、プルリクエストの URL を返すと `not-found` / exit 1 になる。
- [x] AC-003: `gh` が PATH に無い、exit 4（未ログイン）、接続の失敗、リポジトリを解決できない、GitHub のリモートが無い、時間切れのどれでも `unverified` / exit 0 になり、理由が出る。
- [x] AC-004: `gh` に渡る引数は `issue view` の読み取りだけである。
- [x] AC-005: `record` した番号を、別プロセスの `show` が slug で読み出せる。`status: done` の ASK にも書け、書き直すと置き換わり、`--none` で消え、ASK の他の行は変わらない。
- [x] AC-006: ASK が無い、行が無いとき `show` は空で exit 0、壊れた行では exit 1。
- [x] AC-007: `session-commit.sh --issue 65` のコミットの件名と `commit=` の行が `(refs #65)` で終わる。`--issue` なしでは件名が変わらない。
- [x] AC-008: RETRO だけのコミットでは、`--issue` を渡しても refs が付かない。
- [x] AC-009: 不正な `--issue` は exit 2 で、コミットもステージもしない。
- [x] AC-010: ichy-mode の SKILL.md、`shared/hosts.md`、ichy-execute と ichy-fix の SKILL.md、README の日英に、FR-004、FR-005、FR-008、FR-009 の規則がある（文書の契約テスト）。
- [x] AC-011: `./scripts/verify.sh` が通る。

## 6. 設計方針

- 変更するファイル / モジュール: 新規 `issue-refs.sh`（`check` / `record` / `show` / `subject`）と、そのテスト。`session-commit.sh` は件名の組み立てを `issue-refs.sh subject` に任せる。
- 既存パターンとの整合: 番号の置き場所は ASK の `## 前提` の1行にする。`- フェーズ:` と `- 申し送り元:` が同じ形で ASK に残っており、ASK は cleanup まで残り、`判断:` で子に渡り、`find-ask.sh` で slug から1件に決まる。質問が無い依頼では ASK を作らない規則なので、番号の指定があるときだけ ASK を作り、指定された番号を回答として1問記録する（回答が無い ASK は閉じられない）。ユーザには聞かない。
- 読み出しの時点: ASK は `cleanup --apply` で消えるので、`session-scope.sh` の控えと同じ時点で `show` を実行する。
- データ・API・権限: `gh issue view <番号> --json url --jq .url` だけを、プロンプトなし、標準入力なし、上限15秒（`timeout` があるとき。`ICHY_GH_TIMEOUT` で変更可）で実行する。
- 見つからないことの判定: GitHub が番号を解決できないと答えたときの文だけを `not-found` とする。REST の 404 は、権限の無い private リポジトリでも返るので使わない。
- 代替案と却下理由:
  - 新しい種類のセッションファイルや claim に残す: 前者は cleanup の削除対象を変える必要があり、後者は解放で消え、git にも入らない。
  - SPEC に残す: `レビューして直して` では SPEC が作られない。
  - `session-commit.sh` が実在確認もする: 確認は依頼を受けた時点と決まっており、完了の時点で止まると作業が宙に浮く。

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit | `subject` の正常、複数、重複、二重付与、番号なし、不正 | FR-001 / FR-002 のとおり |
| AC-002 | integration | 偽の `gh` が Issue / 解決不可 / PR を返す | found / not-found / not-found |
| AC-003 | integration | `gh` なし、exit 4、不通、リポジトリ不明、リモートなし、時間切れ | unverified、exit 0 |
| AC-004 | integration | 偽の `gh` が引数を記録する | `issue view` だけ |
| AC-005, AC-006 | integration | 実際の `new-ask-file.sh` の ASK に記録、読み出し | 上のとおり |
| AC-007〜AC-009 | integration | 一時リポジトリで `session-commit.sh` | 上のとおり |
| AC-010 | unit | 文書の文言 | 規則がある |
| AC-011 | e2e | `./scripts/verify.sh` | exit 0 |

- 自動化できない残余と理由: PdM と子（LLM）が手順どおりにスクリプトを呼ぶことは、文書の契約テストまでしか自動化できない。実際の GitHub の応答は、ネットワークに出ない制約のため確かめない。
- 手動で確認する場合の操作と合格条件: ログイン済みの環境で `issue-refs.sh check <実在する番号> <無い番号>` を実行し、`found` と `not-found` が出る。

## 8. 未解決の質問

- [x] Q-001 [non-blocking] 複数の番号を指定したとき（置いた前提: `(refs #65, #66)` と1つの括弧に並べる。`振り返り` で複数のセッションを1コミットにするときも同じ）
- [x] Q-002 [non-blocking] 指定した番号がプルリクエストのとき（置いた前提: その番号の Issue は無いので `not-found` とし、理由に `pull-request` と書く）
- [x] Q-003 [non-blocking] 完了の1コミットに `.pistack/` 以外の変更が無いとき（置いた前提: RETRO のコミットなので付けない）

## 9. 実装メモ

- 変更ファイル:
  - `skills/ichy-mode/scripts/issue-refs.sh`、`skills/ichy-mode/scripts/session-commit.sh`
  - `skills/ichy-mode/SKILL.md`、`skills/ichy-execute/SKILL.md`、`skills/ichy-fix/SKILL.md`、`shared/hosts.md`、`README.md`、`README.en.md`
  - `test/ichy-mode/test-issue-refs.sh`、`test/ichy-mode/test-session-cleanup.sh`
- 途中の実装（35be2fe）との突き合わせで直したこと:
  - FR-005: `abandoned` の ASK に `record` できなかった。ほかに ASK が無いときは書けるようにした。
  - FR-006: 同じ slug に ASK が増えると、前の ASK に記録した番号が黙って読めなくなった。行のある最新の ASK から読む。`--none` は読む対象の ASK すべてから行を消す。CRLF の ASK の行も読む。
  - AC-003 / NFR-001: BusyBox の `timeout` は打ち切りを 143 で返すため、理由が `gh exit 143` になっていた。`gh timed out` と出す。35be2fe から CI の verify-bash32 が失敗していた原因である。
  - AC-010: README の日英に、確かめられないときの扱いと、番号が再開時に残ることを足した。
- 検証コマンドと結果:
  - `bash test/ichy-mode/test-issue-refs.sh`: OK（足したケースは 35be2fe のスクリプトでは失敗する）
  - `bash test/ichy-mode/test-session-commit.sh`、`bash test/ichy-mode/test-session-cleanup.sh`: OK
  - `./scripts/verify.sh`: exit 0（all checks passed）
  - CI（コミット 597baf9）: verify と verify-bash32（`./scripts/verify-bash32.sh`、bash 3.2.57）が成功。手元では Docker デーモンが動かず実行していない。
- 残課題:
  - 未確認: 実際の GitHub での `found` / `not-found`。この環境の `gh` は GraphQL が 403 になる。`check` は `unverified` / exit 0 を返した。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-23 | 002 | 初版 |
| 2026-12-23 | 002 | 実装を完了し、検証結果を記録（status: implemented） |
