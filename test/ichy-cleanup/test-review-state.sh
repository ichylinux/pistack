#!/usr/bin/env bash
# review-state.sh が question・regression・must-fix・解決済みを1行で判定すること、
# list-findings.sh --question が question の行を出すこと、ichy-mode が出口を state=resolved で決めること。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RS="$ROOT/skills/ichy-cleanup/scripts/review-state.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-review-state: FAIL: $*" >&2
  exit 1
}

report() { # <file> <blocks...> ; block = "<id> <sev> <state>"
  local f="$1" b id sev st
  shift
  printf -- '---\ntitle: "t"\nstatus: open\n---\n\n## 指摘事項\n\n' >"$f"
  for b in "$@"; do
    read -r id sev st <<<"$b"
    printf '### %s [%s] title %s\n- 場所: a.sh:1\n- 問題: x\n- 状態: %s\n\n' "$id" "$sev" "$id" "$st" >>"$f"
  done
  printf '## 対応ログ\n' >>"$f"
}

report "$tmpd/q.md" "R-001 high fixed" "R-002 medium question"
out="$(bash "$RS" "$tmpd/q.md")"
[[ "$out" == $'state=question\tmust_fix=0\tquestion=1\tregression=0' ]] || fail "one question ($out)"
# must-fix と regression が空でも question は出口にしない
[[ -z "$(bash "$LF" "$tmpd/q.md" --must-fix)" ]] || fail "--must-fix must not list a question"
[[ -z "$(bash "$LF" "$tmpd/q.md" --regression)" ]] || fail "--regression must not list a question"
out="$(bash "$LF" "$tmpd/q.md" --question)"
[[ "$out" == $'R-002\tmedium\tquestion\ttitle R-002' ]] || fail "--question lists the question row ($out)"

report "$tmpd/r.md" "R-001 high open" "R-002 medium regression" "R-003 low question"
out="$(bash "$RS" "$tmpd/r.md")"
[[ "$out" == $'state=regression\tmust_fix=1\tquestion=1\tregression=1' ]] || fail "regression wins ($out)"

report "$tmpd/m.md" "R-001 high open" "R-002 low open"
out="$(bash "$RS" "$tmpd/m.md")"
[[ "$out" == $'state=must-fix\tmust_fix=1\tquestion=0\tregression=0' ]] || fail "must-fix ($out)"

report "$tmpd/ok.md" "R-001 high fixed" "R-002 low open" "R-003 medium wontfix"
out="$(bash "$RS" "$tmpd/ok.md")"
[[ "$out" == $'state=resolved\tmust_fix=0\tquestion=0\tregression=0' ]] || fail "resolved ($out)"

printf -- '---\nstatus: ok\n---\n\n## 指摘事項\n\nなし\n' >"$tmpd/none.md"
out="$(bash "$RS" "$tmpd/none.md")"
[[ "$out" == $'state=resolved\tmust_fix=0\tquestion=0\tregression=0' ]] || fail "no findings is resolved ($out)"

report "$tmpd/u.md" "R-001 high fixed"
printf '<!-- open comment\n' >>"$tmpd/u.md"
out="$(bash "$RS" "$tmpd/u.md")"
[[ "$out" == state=unclosed$'\t'* ]] || fail "unclosed comment ($out)"

set +e
bash "$RS" "$tmpd/missing.md" >/dev/null 2>&1
ec=$?
bash "$RS" >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing report exits 1 (got $ec)"
[[ "$ec2" -eq 2 ]] || fail "no argument exits 2 (got $ec2)"

grep -qF 'review-state.sh' "$MODE" || fail "ichy-mode SKILL.md must name review-state.sh"
grep -qF '`state=resolved`' "$MODE" || fail "ichy-mode SKILL.md must exit the loop on state=resolved"

echo "test-review-state: OK"
