#!/usr/bin/env bash
# find-ask.sh が ASK をファイル名の slug で探し、number 最大の1件を返すこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FA="$ROOT/skills/ichy-ask/scripts/find-ask.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-find-ask: FAIL: $*" >&2
  exit 1
}

S="$tmpd/w/.pistack/sessions"
mkdir -p "$S"
ask() { # <name> <title> <status>
  printf -- '---\ntitle: "%s"\nstatus: %s\n---\n' "$2" "$3" >"$S/$1"
}
ask 2026-12-01-login-改修-004-ASK.md "Login 改修" ready
ask 2026-12-05-login-改修-003-ASK.md "Login 改修" done
ask 2026-11-01-login-改修-010-ASK.md "Login 改修" done
ask 2026-12-06-login-改修-011-ASK.md "Login 改修" in-progress
ask 2026-12-06-login-改修-x-012-ASK.md "Login 改修 X" ready

# 大小文字だけが違うタイトルでも同じ slug の ready / done が見つかる。number 010 が 003 / 004 より勝つ（日付ではない）
out="$(cd "$tmpd/w" && bash "$FA" --title "login 改修" --status done,ready 2>"$tmpd/err")"
[[ "$out" == $'done\t010\t'"$S/2026-11-01-login-改修-010-ASK.md" ]] || fail "largest number wins ($out)"
grep -qxF 'find-ask: 3 matches' "$tmpd/err" || fail "match count on stderr ($(cat "$tmpd/err"))"

out="$(bash "$FA" --slug login-改修 --status in-progress "$S" 2>"$tmpd/err")"
[[ "$out" == $'in-progress\t011\t'"$S/2026-12-06-login-改修-011-ASK.md" ]] || fail "in-progress by slug ($out)"
[[ ! -s "$tmpd/err" ]] || fail "one match prints no count"

out="$(bash "$FA" --title "LOGIN 改修" --status ready "$S")"
[[ "$out" == $'ready\t004\t'* ]] || fail "ready only ($out)"

set +e
bash "$FA" --slug login --status done "$S" >/dev/null 2>&1
ec1=$?
bash "$FA" --slug login-改修 --status abandoned "$S" >/dev/null 2>&1
ec2=$?
bash "$FA" --slug a --title b --status done "$S" >/dev/null 2>&1
ec3=$?
bash "$FA" --slug a "$S" >/dev/null 2>&1
ec4=$?
(cd "$tmpd" && bash "$FA" --slug a --status done >/dev/null 2>&1)
ec5=$?
set -e
[[ "$ec1" -eq 1 ]] || fail "a prefix slug does not match (got $ec1)"
[[ "$ec2" -eq 1 ]] || fail "no status match exits 1 (got $ec2)"
[[ "$ec3" -eq 2 && "$ec4" -eq 2 ]] || fail "usage errors exit 2"
[[ "$ec5" -eq 1 ]] || fail "a missing dir exits 1"
[[ ! -e "$tmpd/.pistack" ]] || fail "the directory is not created"

grep -qF 'find-ask.sh --title "<レビュータイトル>" --status done,ready' "$MODE" ||
  fail "ichy-mode SKILL.md must find a done/ready ASK with find-ask.sh"
grep -qF 'find-ask.sh --slug <slug> --status in-progress' "$MODE" ||
  fail "ichy-mode SKILL.md must find an in-progress ASK with find-ask.sh"

echo "test-find-ask: OK"
