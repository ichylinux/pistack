#!/usr/bin/env bash
# latest-session-file.sh が NNN の順で最新を選び、mtime と別 slug に影響されないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LS="$ROOT/skills/ichy-cleanup/scripts/latest-session-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-latest-session-file: FAIL: $*" >&2
  exit 1
}

mk() { # <name> <status>
  printf -- '---\ntitle: "t"\nstatus: %s\n---\n' "$2" >"$S/$1"
}

S="$tmpd/w/.pistack/sessions"
mkdir -p "$S"
mk 2026-12-01-foo-001-SPEC.md implemented
mk 2026-12-01-foo-002-REVIEW.md partial
mk 2026-12-02-foo-003-REVIEW.md ok
mk 2026-12-03-foo-bar-009-REVIEW.md open
mk 2026-12-03-other-010-REVIEW.md open
# 002 を新しい mtime にしても 003 を返す
touch -t 203001010000 "$S/2026-12-01-foo-002-REVIEW.md"

out="$(cd "$tmpd/w" && bash "$LS" --slug foo)"
[[ "$out" == "$S/2026-12-02-foo-003-REVIEW.md" ]] || fail "newest REVIEW by NNN, not mtime ($out)"

out="$(bash "$LS" --slug foo --kind SPEC "$S")"
[[ "$out" == "$S/2026-12-01-foo-001-SPEC.md" ]] || fail "--kind SPEC ($out)"

out="$(bash "$LS" --slug foo --kind any "$S")"
[[ "$out" == "$S/2026-12-02-foo-003-REVIEW.md" ]] || fail "--kind any ($out)"

out="$(bash "$LS" --slug foo-bar "$S")"
[[ "$out" == "$S/2026-12-03-foo-bar-009-REVIEW.md" ]] || fail "other slug only ($out)"

# superseded は既定で外す
mk 2026-12-02-foo-003-REVIEW.md superseded
out="$(bash "$LS" --slug foo "$S")"
[[ "$out" == "$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "superseded is skipped ($out)"
out="$(bash "$LS" --slug foo --include-superseded "$S")"
[[ "$out" == "$S/2026-12-02-foo-003-REVIEW.md" ]] || fail "--include-superseded ($out)"

# 相対パスでも絶対パスを返す
out="$(cd "$tmpd/w" && bash "$LS" --slug foo .pistack/sessions)"
[[ "$out" == "$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "absolute path from a relative dir ($out)"

set +e
bash "$LS" --slug none "$S" >/dev/null 2>&1
ec=$?
bash "$LS" "$S" >/dev/null 2>&1
ec2=$?
bash "$LS" --slug foo --kind ASK "$S" >/dev/null 2>&1
ec3=$?
(cd "$tmpd" && bash "$LS" --slug foo >/dev/null 2>&1)
ec4=$?
set -e
[[ "$ec" -eq 1 ]] || fail "no match exits 1 (got $ec)"
[[ "$ec2" -eq 2 ]] || fail "missing --slug exits 2 (got $ec2)"
[[ "$ec3" -eq 2 ]] || fail "bad --kind exits 2 (got $ec3)"
[[ "$ec4" -eq 1 ]] || fail "missing dir exits 1 (got $ec4)"
[[ ! -e "$tmpd/.pistack" ]] || fail "the directory is not created"

grep -qF 'latest-session-file.sh --slug <slug>' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must name latest-session-file.sh for the newest REVIEW"

echo "test-latest-session-file: OK"
