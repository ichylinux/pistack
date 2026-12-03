---
title: "retro後のcleanup"
slug: "retro後のcleanup"
session_date: 2026-12-03
date: 2026-12-03
sources:
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-001-SPEC.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-002-REVIEW.md"
  - "/agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-003-REVIEW.md"
session_id: "retro後のcleanup/2026-12-03/1"
status: draft
---

# RETRO: retro後のcleanup

## 対象セッション

- slug: retro後のcleanup
- セッション開始日: 2026-12-03
- ファイル:
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-001-SPEC.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-002-REVIEW.md
  - /agent/repos/pistack/.pistack/sessions/2026-12-03-retro後のcleanup-003-REVIEW.md

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 実装してとレビューして直しては、retro のあと cleanup する

- 背景: `ichy-mode` では、`実装して` と `レビューして直して` が `list-findings.sh --must-fix` が空でループを抜けたあと、同タイトルで `retro` を1回起動してファイルを残して終わる。セッション完了の依頼だけが、RETRO の保存を確認してからそのタイトルの `cleanup --apply` に進む。
- 決定: その2依頼も、空で抜けたら同タイトルで `retro` を1回だけ起動する。渡す対象と入力レポートは、そのセッションの最新 `*-REVIEW.md` の絶対パスだけである。返った RETRO の絶対パスが実在することを確認してから、そのタイトルだけ `cleanup --apply` する。続きの条件はセッション完了と同じである。最新 REVIEW の `--must-fix` が空で、RETRO が実在するときだけ cleanup する。初回レビューで既に空で `fix` が0回のときも同じ。再開が `review-open` でも、依頼がこの2つなら、ループ出口の `retro` を1回確認したあと同じ `cleanup --apply` をする。must-fix が残るとき、最大3周または前の周と ID が減らないとき、`retro` が失敗したとき、RETRO が保存されていないとき、question が残るとき、最初から `--must-fix` が空でループに入らないときは、retro も cleanup もしない。件数は再確認しない。ドライランでユーザに戻らない。`retro` は2回起動しない。`retro` のタスク文に「ユーザは削除を承認済み」とは書かない。`--force` は書かない。`cleanup --apply` はサブエージェントに渡し、そのタスク文にだけ「ユーザは削除を承認済み」と明記する。PdM は直接削除しない。削除はそのタイトルの SPEC / REVIEW / ASK だけである。RETRO は残す。`--allow-tracked` は使わない。`レビューして` 単独、`指摘に対応して`、`仕様だけ先に` は retro も cleanup も足さない。`解決済みを掃除して` はドライランのあとユーザ確認のままである。
- 理由: 依頼が、成功した retrospective のあと cleanup を続けると決めている。ファイルを残す案は、その依頼に合わない。セッション完了の行の条件を短くする案は、条件を弱めるなという依頼に合わない。前提は、報告フォーマット、序盤ゲート、失敗時、`HOSTS.md`、cleanup のスクリプト、`dispatch.sh` の判定を変えないこと。`レビューして`、`指摘に対応して`、`仕様だけ先に`、`解決済みを掃除して` の行は一字不変である。
- 影響: `skills/ichy-mode/SKILL.md` の手順、標準パターン、未完了セッション、サブエージェントへのタスク文、やらないこと。`test/ichy-mode/test-session-cleanup.sh`。セッション完了の行と上の4行は HEAD と一字同一のまま。003 は `status: ok`。指摘はなし。

### D-002 cleanup の対象は、そのセッションの SPEC または REVIEW の絶対パス

- 背景: 002 は、3依頼の文面と図は仕様と一致するが、cleanup へ渡す `対象` がセッションファイルに固定されていない、と指摘した（R-001）。タスク文は「そのタイトルの SPEC / REVIEW / ASK だけ」「他タイトルと未解決セッションは消さない」「ドライランでユーザに戻らない」「ユーザは削除を承認済み」と書く。同じテンプレートは cleanup の `入力レポート` を n/a にし、`対象` は名指しが無ければ未完了セッション、それも無ければ未コミット変更である。ループを空で抜けたあとの REVIEW は `review-open` に残らないので、`対象` はコード差分になりうる。子が従う削除は引数なしの `cleanup-reviews.sh --apply` であり、`.pistack/sessions` 全体の解決済みセッションを消す。同じ slug に限るのは、SPEC か REVIEW の明示パスを渡したときだけである。承認済みかつドライランで戻らないので、ドライランに他タイトルの DELETE が出てもユーザに聞けない。R-002 は、追加した契約テストがその文の有無だけを見て、この手渡しのままでも `test-session-cleanup.sh` と `./scripts/verify.sh` が exit 0 だった、と指摘した。
- 決定: この3依頼の `cleanup --apply` では、`対象` にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書く。cleanup の `対象` はそのセッションの SPEC または REVIEW の絶対パスである。`入力レポート` は n/a のまま。子はそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない。この3依頼では引数なしの `cleanup-reviews.sh --apply` を使わない。`--force` と `--allow-tracked` は書かない。テンプレートの `対象` にも同じパスを書く。cleanup のスクリプトは変えない。`解決済みを掃除して` の行とセッション完了の行は変えない。
- 理由: 前提は他タイトルを消さないことであり、スクリプトは変えない。`cleanup-reviews.sh` は引数が空なら対象を `$PWD/.pistack/sessions` にし、ディレクトリモードでは slug で絞らない。明示の SPEC または REVIEW だけが同じ slug のセッション全体になる。追跡ファイルは `--allow-tracked` なしでは残るが、未追跡の解決済み SPEC / REVIEW / ASK は引数なしで消える。
- 影響: `skills/ichy-mode/SKILL.md` の手順、タスク文、テンプレートの `対象`。`test/ichy-mode/test-session-cleanup.sh` が、手順とタスク文の両方で、絶対パス、引数なしでは実行しない、この3依頼では引数なしの `cleanup-reviews.sh --apply` を使わない、を固定する。文を落とすと exit 1。現行は exit 0。003 で R-001 と R-002 は fixed。解決済みの別 slug は明示パスの `--apply` で残る。RETRO は探索も削除もしない。

### D-003 README の retro から cleanup はラベル無しの1本

- 背景: README の図はサブエージェント間の遷移である。retro に着く3依頼は、実装して、レビューして直して、セッション完了であり、みな cleanup へ進む。
- 決定: `retro --> cleanup` はラベル無しの1行にする。`retro --> [*]: レビューして直して` と `retro --> [*]: 実装して` と `retro --> cleanup: セッション完了まで進める` は置かない。`cleanup --> [*]` はラベル無しのまま。他の状態宣言と遷移、見出しの節順、スキル一覧の `###` 順は変えない。
- 理由: 着いた3依頼の次が1つの出口なので、ラベルは付けない。依頼ラベルを残す案は却下。
- 影響: `README.md` の mermaid。`test/tooling/test-readme-session-flow.sh`。003 は、図がラベル無しの `retro --> cleanup` だけで、その3本が無いことを確認した。そのテストは exit 0。

### D-004 観測は文書の文言。変えるファイルは技能文書と図と文書テスト

- 背景: ループ後の cleanup を、cleanup のスクリプトや `dispatch.sh` の判定に足すと、依頼の範囲を越える。完了は自動テストで観測する。
- 決定: 変えるファイルは `skills/ichy-mode/SKILL.md`、`README.md` のセッションの流れ、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-readme-session-flow.sh`、この SPEC だけである。cleanup のスクリプト、`dispatch.sh`、`HOSTS.md` は変えない。遷移の観測は文書の文言をテストが固定する。スクリプトの判定は足さない。断言を消して緩めない。セッション完了の行は維持し、実装してとレビューして直しての行と、矛盾していた複製だけを同じ続きに書き換える。
- 理由: NFR-001 と NFR-002。設計方針は、既存の削除条件の行を維持し、矛盾していた複製だけを同じ続きにすること。
- 影響: 003 の差分に `cleanup-reviews.sh`、`dispatch.sh`、`HOSTS.md` は無い。`bash test/ichy-mode/test-session-cleanup.sh`、`bash test/tooling/test-readme-session-flow.sh`、`./scripts/verify.sh` は exit 0。4行とセッション完了の行は HEAD と一字同一で、テストが1文字比較で固定する。複製で「削除件数」を「削除件」に、「終了する」を「終了し」に、セッション完了の行から「件数は再確認しない。」を外すと、いずれも exit 1。

## 学び・教訓

- 「そのタイトルだけ」「他タイトルは消さない」と書いても、cleanup の `対象` がセッションファイルの絶対パスでなければ削除範囲にならない。名指しが無いときは、子の既定が引数なしの `cleanup-reviews.sh --apply` になり、`.pistack/sessions` 全体の解決済みを消す。同じ slug に限るのは SPEC か REVIEW の明示パスを渡したときだけ。次は、対象の絶対パスと、引数なしでは実行しないことを、手順とタスク文の両方に書く。
- 文言の有無テストは、見ている文が手渡しの実体でなければ、欠陥があっても exit 0 になる。002 では「他タイトルは消さない」等の有無だけで、対象パスと引数なし禁止を見ていなかった。次は、その文を assert にし、文を落とすと FAIL することを確認してから足す。変異は作業ツリーではなく複製で行う。
- 条件を弱めるな、という行は短くしない。矛盾していた複製だけを同じ続きに書き換え、残す行は一字不変にする。

## 再利用できるパターン

- タイトル単位の削除の手渡し: `対象` はそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パス。子はそのパスを `cleanup-reviews.sh --apply` に渡す。`入力レポート` は n/a。引数なしでは実行しない。`--force` と `--allow-tracked` は書かない。「ユーザは削除を承認済み」は cleanup のタスク文だけ。PdM は直接削除しない。RETRO は残す。
- 文書契約: `test-session-cleanup.sh` が手順節とタスク文節の文言を固定する。複製でその文だけを外すと exit 1、実ツリーは exit 0。残す行は HEAD と一字比較で、1文字変えると exit 1。
- 図で、同じ状態に着いた依頼の次が1つの出口なら、矢印はラベル無しの1本にする。retro に着く3依頼の次は cleanup なので、`retro --> cleanup` はラベル無し。

## 想定外だったこと

- 期待は、FR-002 と FR-003 の「そのタイトルだけ」「他タイトルと未解決セッションは消さない」で削除範囲が絞られること。実際は、002 の時点で `対象` がセッションファイルに固定されておらず、子の既定は引数なしで解決済みセッションをまとめて消す。承認済みかつドライランで戻らないので、他タイトルの DELETE が出てもユーザに聞けない。次回は、最初のタスク文から明示パスと引数なし禁止を書く。003 で R-001 は fixed。
- 期待は、追加した契約テストが削除対象を守ること。実際は、文の有無だけで、対象パスと引数なし禁止を見ていなかった。R-001 の手渡しのままでも `test-session-cleanup.sh` と `./scripts/verify.sh` は exit 0 だった。次回は、その文を assert に入れ、落とすと FAIL することを先に見る。003 で R-002 は fixed。

## 次回への申し送り

- 003 は `status: ok`。指摘はなし。R-001 と R-002 は fixed。SPEC の未解決の質問はなし。
- 子が実際に渡す argv は観測していない。削除範囲は `cleanup-reviews.sh`、`test/ichy-cleanup/test-cleanup-reviews.sh`、SKILL の手順から読んだ。`./scripts/verify.sh --links` は実行していない。
- 文言の変異は `/tmp/recheck-cleanup` の複製で行い、作業ツリーの `skills/ichy-mode/SKILL.md` は変えていない。
- 合格は `bash test/ichy-mode/test-session-cleanup.sh`、`bash test/tooling/test-readme-session-flow.sh`、`./scripts/verify.sh` の exit 0。いずれも exit 0。`list-open-sessions.sh` は `no open session` だった。
