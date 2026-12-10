#!/usr/bin/env bash
# find-ask.sh: ASK を slug（タイトルから同じ規則で作る）と status で探す。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FA="$ROOT/skills/ichy-ask/scripts/find-ask.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-find-ask: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

ask() { # <file> <title> <status>
  printf -- '---\ntitle: "%s"\nstatus: %s\n---\n\n# ASK\n' "$2" "$3" >"$1"
}

w="$tmpd/w"
s="$w/.pistack/sessions"
mkdir -p "$s"
ask "$s/2026-01-01-login-改修-004-ASK.md" "Login 改修" ready
ask "$s/2026-01-05-login-改修-003-ASK.md" "Login 改修" done
ask "$s/2026-01-02-login-改修-010-ASK.md" "Login 改修" done
ask "$s/2026-01-09-login-改修-011-ASK.md" "Login 改修" abandoned
ask "$s/2026-01-03-other-001-ASK.md" "Other" ready
sp="$(cd "$s" && pwd -P)"

# 大小文字だけが違うタイトルでも見つかる。NNN 003 と 010 なら 010（日付ではなく NNN）。
out="$(cd "$w" && bash "$FA" --title 'login 改修' --status done,ready 2>"$tmpd/err")"
assert_eq "$out" $'done\t010\t'"$sp/2026-01-02-login-改修-010-ASK.md" "largest NNN among done/ready"
grep -qx 'find-ask: 3 matches' "$tmpd/err" || fail "multiple matches should be counted: $(cat "$tmpd/err")"

out="$(bash "$FA" --slug login-改修 --status ready "$s")"
assert_eq "$out" $'ready\t004\t'"$sp/2026-01-01-login-改修-004-ASK.md" "ready only"

set +e
(cd "$w" && bash "$FA" --title 'Login 改修' --status in-progress >/dev/null 2>&1)
rc=$?
set -e
assert_eq "$rc" 1 "no in-progress ASK"

set +e
bash "$FA" --title a --slug b --status done >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 2 "title and slug together"

grep -qF 'find-ask.sh --title "<レビュータイトル>" --status done,ready' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode should find the gate ASK with find-ask.sh"
grep -qF 'find-ask.sh --slug <slug> --status done,ready' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode resume should find the ASK with find-ask.sh"

echo "test-find-ask: OK"
