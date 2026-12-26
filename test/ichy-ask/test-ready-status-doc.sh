#!/usr/bin/env bash
# ASK の status ready（ヒアリングを終え、実装を待つ ASK）の文書契約。
# 付ける判断、セッショントークでの閉じ方、タスクメモへの出し方、execute が done にする時点、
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
has "$ask" '`ichy-execute` は、その ASK から SPEC を作ったあとで `done` にする。'

mode=skills/ichy-mode/SKILL.md
has "$mode" '`ready`（ヒアリングを終え、実装を待つ ASK）で同じ slug の SPEC が無いものである。'
lacks "$mode" 'フロントマターの `status` が `in-progress` のものだけである。'
has "$mode" '閉じ方は、PdM がセッショントークの回答の内容で判断する。回答に、このあと `execute` が SPEC にして実装する内容があれば `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready`、無ければ `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done` を実行し、exit 0 になるまで待つ。'
has "$mode" '`実装して` と `仕様だけ先に`（実装に進むセッショントーク）は、通常 `ready` である。`レビューして直して` と `指摘に対応して` は SPEC を作らないので、通常 `done` である。依頼の経路ではなく、回答の内容が決める。'
has "$mode" 'どちらにするかが明らかでないとき（pistack を実行しているアプリとして対応すべきことが明らかでないとき）は、ユーザに1問だけ確認する。'
has "$mode" 'ユーザに質問を戻すのは、この打ち切りと、上の閉じ方の確認だけである。'
lacks "$mode" 'ユーザに質問を戻すのは、この打ち切りだけである。'
has "$mode" '同じタイトルで `status: done` または `status: ready` の ASK が既にあるときは、セッショントークをやり直さない。'
has "$mode" '`title` がレビュータイトルと同じで、`status` が `done` または `ready` のものを使う。'
has "$mode" '`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、セッショントークはやり直さない。'
has "$mode" '`status: ready` の ASK なら、質問をせず、その ASK の絶対パスを `判断:` に渡して `execute` から同じ流れに入る。'
has "$mode" '`status: ready` の ASK の行を選んだときは、続きを書かず、質問もしない。'
has "$mode" '全項目が回答済みのときは、手順6に従って回答の内容で `bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready` か `--status done` を実行し（通常 `ready`）、exit 0 を確かめ、'
lacks "$mode" '全項目が回答済みのときは、`bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status ready` を実行して exit 0 を確かめ、'
lacks "$mode" '6. execute、review、fix は、ASK の `status` が `done` になるまで起動しない。'

exe=skills/ichy-execute/SKILL.md
has "$exe" 'SPEC の元にした ASK（`判断:` の値、または依頼に書かれた ASK のパス）の `status` が `ready`（ヒアリングを終え、実装を待つ ASK）なら、SPEC を作ったあとで `done` にする。'
lacks "$exe" '`判断:` の値が ASK の絶対パスで、その ASK の `status` が `ready`'
has "$exe" 'bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done'
has "$exe" '`ready` 以外の ASK の status は変えない。'

has skills/ichy-cleanup/SKILL.md '`ready` の ASK だけの slug は振り返りの対象にも削除の対象にもならない。'
has skills/ichy-cleanup/SKILL.md '`ready` の ASK は、`ichy-execute` がその ASK から SPEC を作ったときに `done` になる。'
has skills/ichy-cleanup/SKILL.md '同じ slug の SPEC がある `ready` の ASK は、その ASK から SPEC を作った `ichy-execute`、または利用者が `finalize-ask.sh <ask> --status done` で `done` にする（開き直してタスクメモから進めない）。'
has skills/ichy-cleanup/SKILL.md '閉じる前に、その SPEC がこの ASK から作られたものかを確かめる。'
lacks skills/ichy-cleanup/SKILL.md '同じ slug の SPEC がある `ready` の ASK は、`finalize-ask.sh <ask> --status done` で閉じる（開き直してタスクメモから進めない）。'
has skills/ichy-retrospective/SKILL.md '`ready` の ASK だけの slug は対象にならない。'
has skills/ichy-retrospective/SKILL.md '| ASK が `status: abandoned` / `in-progress` / `ready` |'
has skills/ichy-review/SKILL.md '`resume` のとき、同じ slug の ASK が `status: done` または `status: ready` なら、セッショントークはやり直さない。'

echo "test-ready-status-doc: OK"
