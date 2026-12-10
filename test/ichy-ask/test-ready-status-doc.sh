#!/usr/bin/env bash
# ASK の status ready（ヒアリングを終え、実装を待つ ASK）の文書契約。
# 付ける判断、序盤ゲートでの閉じ方、タスクメモへの出し方、execute が done にする時点、
# cleanup と振り返りで done として扱わないことを、各 SKILL.md が書いているか検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-ready-status-doc: FAIL: $*" >&2
  exit 1
}

has() { # <file> <needle>
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() { # <file> <needle>
  if grep -qF -- "$2" "$1"; then
    fail "$1 still has the old wording: $2"
  fi
}

ask=skills/ichy-ask/SKILL.md
has "$ask" 'finalize-ask.sh "<ASK パス>" --status ready'
has "$ask" '`ready` は、ヒアリングを終え、実装を待つ ASK である。'
has "$ask" 'pistack を実行しているアプリとして対応すべきことが明らかでなければ、ユーザに1問だけ確認する。'
has "$ask" '`ready` の ASK は、`ichy-execute` がその ASK から SPEC を作ったときに `done` にする。'
has "$ask" '`in-progress` → `ready` / `done` / `abandoned`、`ready` → `done`'
has "$ask" '状態: in-progress | ready | done | abandoned'
lacks "$ask" '`status`（`in-progress` → `done` / `abandoned`）'

mode=skills/ichy-mode/SKILL.md
has "$mode" '`ready`（ヒアリングを終え、実装を待つ ASK）で同じ slug の SPEC が無いものである。'
lacks "$mode" 'フロントマターの `status` が `in-progress` のものだけである。'
has "$mode" '`実装して` と `仕様だけ先に`（実装に進むゲート）は、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready` が exit 0 になるまで待つ。'
has "$mode" '`レビューして直して` と `指摘に対応して` は SPEC を作らないので、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done` が exit 0 になるまで待つ。'
has "$mode" '同じタイトルで `status: done` または `status: ready` の ASK が既にあるときは、序盤ゲートをやり直さない。'
has "$mode" '`title` がレビュータイトルと同じで、`status` が `done` または `ready` のものを使う。'
has "$mode" '`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、序盤ゲートはやり直さない。'
has "$mode" '`status: ready` の ASK なら、質問をせず、その ASK の絶対パスを `判断:` に渡して `execute` から同じ流れに入る。'
has "$mode" '`status: ready` の ASK の行を選んだときは、続きを書かず、質問もしない。'
lacks "$mode" '6. execute、review、fix は、ASK の `status` が `done` になるまで起動しない。'

exe=skills/ichy-execute/SKILL.md
has "$exe" 'その ASK の `status` が `ready`（ヒアリングを終え、実装を待つ ASK）なら、SPEC を作ったあとで `done` にする。'
has "$exe" 'bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done'
has "$exe" '`ready` 以外の ASK の status は変えない。'

has skills/ichy-cleanup/SKILL.md '`ready` の ASK だけの slug は振り返りの対象にも削除の対象にもならない。'
has skills/ichy-cleanup/SKILL.md '`ready` の ASK は、`ichy-execute` がその ASK から SPEC を作ったときに `done` になる。'
has skills/ichy-retrospective/SKILL.md '`ready` の ASK だけの slug は対象にならない。'
has skills/ichy-retrospective/SKILL.md '| ASK が `status: abandoned` / `in-progress` / `ready` |'
has skills/ichy-review/SKILL.md '`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、序盤ゲートはやり直さない。'

echo "test-ready-status-doc: OK"
