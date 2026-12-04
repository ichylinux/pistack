---
genre: "セッション削除"
slug: "cleanup"
---

# セッション削除

## ADR-001 削除は cleanup だけが行う。ASK も SPEC / REVIEW と一緒に削除する

- id: ADR-001
- status: accepted
- source: ichy-retrospective D-006
- 背景: 削除の責務が2スキルに割れると、どちらが消したか追えなくなる。ASK は従来 cleanup の対象外で、セッション削除後に孤児として残っていた。
- 決定: retro は保存だけ行い、何も消さない。同じセッションの ASK は cleanup が SPEC / REVIEW と一緒に削除する。未解決セッションの ASK は `KEEP ... <- session unresolved` で残し、明示パスは従来どおり `not a report name` で拒否する。`--keep-latest` / `--keep-superseded` でも解決済みセッションの ASK は残さない。
- 理由: 削除の入口を1つに保てる。ASK の内容は RETRO に移っている前提を置けるので孤児を残さない。
- 影響: cleanup の ASK は残す仕様を反転させる。ASK の材料化は retrospective ジャンルの ADR に従う。

## ADR-002 3依頼の cleanup はそのセッションの SPEC か REVIEW の絶対パスを対象にする

- id: ADR-002
- status: accepted
- source: retro後のcleanup D-002
- 背景: cleanup へ渡す対象がセッションファイルに固定されておらず、引数なしの `cleanup-reviews.sh --apply` は `.pistack/sessions` 全体の解決済みセッションを消しうる。ループを空で抜けたあとの REVIEW は `review-open` に残らないので、対象はコード差分になりうる。
- 決定: 実装して・レビューして直して・セッション完了の cleanup --apply では、対象にそのセッションの最新 `*-REVIEW.md` または SPEC の絶対パスを書く。入力レポートは n/a のまま。子はそのパスを `cleanup-reviews.sh --apply` に渡し、引数なしでは実行しない。`--force` と `--allow-tracked` は書かない。テンプレートの対象にも同じパスを書く。cleanup のスクリプトは変えない。
- 理由: 前提は他タイトルを消さないこと。`cleanup-reviews.sh` は引数が空なら `$PWD/.pistack/sessions` を対象にし、ディレクトリモードでは slug で絞らない。明示の SPEC か REVIEW だけが同じ slug のセッション全体になる。
- 影響: `skills/ichy-mode/SKILL.md` の手順・タスク文・テンプレートの対象。`test-session-cleanup.sh` が絶対パス、引数なしでは実行しない、を固定する。

