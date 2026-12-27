#!/usr/bin/env bash
# new-review-file.sh --supersede-previous が前回レポートを superseded にし、
# 新しいレポートの supersedes に書き、セッションが再開対象から外れること。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
LOS="$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-supersede-previous: FAIL: $*" >&2
  exit 1
}

fm_status() { awk 'NR==1&&/^---/{f=1;next} f&&/^---/{exit} f&&/^status:/{sub(/^status:[ \t]*/,"");print;exit}' "$1"; }

w="$tmpd/w"
mkdir -p "$w"
(cd "$w" && git init -q && git config user.email t@example.com && git config user.name t)
S="$w/.pistack/sessions"
r1="$(cd "$w" && bash "$NF" "Topic")"
# 002 は partial（high を1件残す）。対応ログの記入あり
r2="$(cd "$w" && bash "$NF" "Topic")"
python3 - "$r2" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("status: open", "status: partial", 1)
s = s.replace("\nなし\n", "\n### R-001 [high] left\n- 場所: a.sh:1\n- 問題: x\n- 状態: open\n", 1)
s = s.rstrip("\n") + "\n\n- 2026-12-10 R-001: 未対応\n"
open(p, "w", encoding="utf-8").write(s)
PY
# 001 は superseded にしておく（選ばれない）
sed -i.bak 's/^status: open$/status: superseded/' "$r1" && rm -f "$r1.bak"
# mtime で 001 を新しくしても 002 を選ぶ
touch -t 203001010000 "$r1"
(cd "$w" && git add -A && git commit -qm init)

out="$(cd "$w" && bash "$NF" "Topic" --supersede-previous 2>"$tmpd/err")"
[[ "$out" == "$S/"*"-topic-003-REVIEW.md" ]] || fail "a new 003 report is made ($out)"
[[ "$(fm_status "$r2")" == "superseded" ]] || fail "002 becomes superseded"
[[ "$(fm_status "$r1")" == "superseded" ]] || fail "001 stays superseded"
grep -qF "supersedes: [\"${r2##*/}\"]" "$out" || fail "003 records 002 in supersedes"
grep -qxF "supersede: $r2" "$tmpd/err" || fail "stderr names the superseded report ($(cat "$tmpd/err"))"
grep -qxF "fix-log: yes" "$tmpd/err" || fail "stderr reports the fix log"

# 003 を指摘0件の ok にすると、未完了セッションは無い
bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$out" >/dev/null
los="$(cd "$w" && bash "$LOS")"
[[ "$los" == "no open session" ]] || fail "no open session after the re-review ($los)"
# ディレクトリ指定の list-findings も superseded の 002 を選ばない
touch -t 203101010000 "$r2"
set +e
pick="$(cd "$w" && bash "$LF" .pistack/sessions --all 2>&1)"
set -e
[[ "$pick" != *"R-001"$'\t'"high"$'\t'"open"* ]] || fail "list-findings must not pick the superseded 002"

# 前回が無いとき: supersede: none、supersedes は []
w2="$tmpd/w2"
mkdir -p "$w2"
o2="$(cd "$w2" && bash "$NF" "Fresh" --supersede-previous 2>"$tmpd/err2")"
grep -qxF "supersede: none" "$tmpd/err2" || fail "no previous report prints supersede: none"
grep -qxF "supersedes: []" "$o2" || fail "no previous report keeps supersedes []"

# 前回に status 行が無いとき: exit 1 で何も作らない
o3="$(cd "$w2" && bash "$NF" "Broken")"
sed -i.bak '/^status:/d' "$o3" && rm -f "$o3.bak"
before="$(ls "$w2/.pistack/sessions" | sort)"
set +e
(cd "$w2" && bash "$NF" "Broken" --supersede-previous >/dev/null 2>&1)
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "a previous report without status exits 1 (got $ec)"
[[ "$(ls "$w2/.pistack/sessions" | sort)" == "$before" ]] || fail "nothing is created on failure"

# フラグなしでは前回を変えない
o4="$(cd "$w2" && bash "$NF" "Fresh")"
[[ "$(fm_status "$o2")" == "open" ]] || fail "without the flag the previous report is unchanged"
grep -qxF "supersedes: []" "$o4" || fail "without the flag supersedes stays []"

grep -qF -- '--supersede-previous' "$ROOT/skills/ichy-review/SKILL.md" ||
  fail "ichy-review SKILL.md must use --supersede-previous for a re-review"

echo "test-supersede-previous: OK"
