#!/usr/bin/env bash
# new-review-file.sh --supersede-previous: 再レビューの supersede をスクリプトが行う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
LOS="$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-supersede-previous: FAIL: $*" >&2
  exit 1
}

fm() { # <file> <key>
  awk -v k="$2" 'NR == 1 && /^---$/ { f = 1; next } f && /^---$/ { exit } f && index($0, k ":") == 1 { sub(/^[^:]*:[ ]*/, ""); print; exit }' "$1"
}

w="$tmpd/w"
mkdir -p "$w"
cd "$w"

# 前回が無ければ supersede: none で、supersedes は空。
first="$(bash "$NR" --supersede-previous "Super Title" 2>"$tmpd/err1")"
grep -qx 'supersede: none' "$tmpd/err1" || fail "first run should say supersede: none"
[[ "$(fm "$first" supersedes)" == "[]" ]] || fail "first supersedes should be empty"

# 002 を partial（high 1 件 open）にし、対応ログを書く。
d="$w/.pistack/sessions"
second="$(bash "$NR" "Super Title")"
python3 - "$second" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
s = s.replace("status: open", "status: partial", 1)
s = s.replace("\nなし\n", "\n### R-001 [high] 残った\n- 場所: a:1\n- 問題: p\n- 状態: open\n", 1)
s = s.rstrip("\n") + "\n- 2026-01-01 R-001: 未対応\n"
open(p, "w", encoding="utf-8").write(s)
PY
[[ "$(bash "$LOS")" == *"$(basename "$second")"* ]] || fail "setup: 002 should be an open session"

third="$(bash "$NR" --supersede-previous "Super Title" 2>"$tmpd/err3")"
grep -qx "supersede: $second" "$tmpd/err3" || fail "stderr should name the superseded report: $(cat "$tmpd/err3")"
grep -qx 'fix-log: yes' "$tmpd/err3" || fail "fix-log should be yes"
[[ "$(fm "$second" status)" == "superseded" ]] || fail "002 should be superseded"
[[ "$(fm "$first" status)" == "open" ]] || fail "001 should be left alone (already older than 002)"
[[ "$(fm "$third" supersedes)" == "[\"$(basename "$second")\"]" ]] || fail "003 supersedes: $(fm "$third" supersedes)"
grep -q '^### R-001 \[high\] 残った' "$second" || fail "the old body must stay"

# 003 を ok にすると、002 はもう未完了セッションに出ない。
sed -i.bak 's/^status: open$/status: ok/' "$third" && rm -f "$third.bak"
sed -i.bak 's/^status: open$/status: superseded/' "$first" && rm -f "$first.bak"
out="$(bash "$LOS")"
[[ "$out" == "no open session" ]] || fail "after supersede, list-open-sessions: $out"

# 対応ログが空なら fix-log: no。
fourth="$(bash "$NR" --supersede-previous "Super Title" 2>"$tmpd/err4")"
grep -qx "supersede: $third" "$tmpd/err4" || fail "fourth should supersede 003"
grep -qx 'fix-log: no' "$tmpd/err4" || fail "fix-log should be no"

# 前回に status: 行が無ければ、何も作らず exit 1。
grep -v '^status:' "$fourth" >"$tmpd/nostatus" && cat "$tmpd/nostatus" >"$fourth"
before="$(ls "$d" | sort)"
set +e
bash "$NR" --supersede-previous "Super Title" >/dev/null 2>"$tmpd/err5"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "missing status line should exit 1 (got $rc)"
grep -q 'no status: line' "$tmpd/err5" || fail "missing status message"
[[ "$(ls "$d" | sort)" == "$before" ]] || fail "a failed supersede must not create a file"

# 別タイトルの REVIEW は対象にしない。
other="$(bash "$NR" --supersede-previous "Other Title" 2>"$tmpd/err6")"
grep -qx 'supersede: none' "$tmpd/err6" || fail "other title should not supersede"
[[ -f "$other" ]] || fail "other title file missing"

echo "test-supersede-previous: OK"
