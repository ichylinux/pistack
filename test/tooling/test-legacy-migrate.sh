#!/usr/bin/env bash
# 旧形式のリネーム手順は残さない。手順の実行はしない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$ROOT/skills/ichy-review/SKILL.md"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-legacy-migrate: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

# AC-001: 手順のコードブロックとリネーム文は無く、探索されない記述は残る
procedure="$(
  awk '
    /^[[:space:]]*(```|~~~)/ {
      if (in_code) {
        in_code = 0
        if (match_block) { printf "%s", buf; exit }
      } else {
        in_code = 1
        buf = ""
        match_block = 0
      }
      next
    }
    in_code {
      buf = buf $0 "\n"
      if ($0 ~ /pdir=\.pistack\/sessions/ || $0 ~ /-REVIEW-\*\.md/) match_block = 1
    }
  ' "$SKILL"
)"
[[ -z "$procedure" ]] || fail "SKILL.md still has a rename procedure block"
assert_not_contains "$(cat "$SKILL")" 'pdir=.pistack/sessions' "SKILL.md must not contain the procedure"
assert_not_contains "$(cat "$SKILL")" '残したい旧レポートは、保存先で次を実行してリネームする' "SKILL.md must not tell the reader to rename"
assert_contains "$(cat "$SKILL")" '旧形式' "SKILL.md must still name the old format"
assert_contains "$(cat "$SKILL")" '探索されない' "SKILL.md must still say the old format is not scanned"
for script in "$LF" "$CR"; do
  assert_not_contains "$(cat "$script")" 'rename to' "$script must not instruct a rename"
done

write_report() { # <path> <status> <body>
  cat >"$1" <<EOF
---
status: $2
---
### R-001 [high] $3

- 状態: $2
EOF
}

listing() { # <dir> <outfile>
  local f
  : >"$2"
  for f in "$1"/*; do
    [[ -f "$f" ]] || continue
    printf '%s\n' "${f##*/}"
  done | sort >"$2"
}

# AC-002: 旧形式2件と無関係1件。件数だけ出て rename せず、本文は出ず、名前は変わらない
d="$tmpd/mixed"
mkdir -p "$d"
write_report "$d/2025-01-01-REVIEW-alpha-001.md" open "LEGACY ALPHA BODY"
write_report "$d/2025-01-02-REVIEW-beta-001.md" open "LEGACY BETA BODY"
echo 'not a report' >"$d/notes-REVIEW-bar.md"
listing "$d" "$tmpd/mixed-before"

set +e
out="$("$LF" "$d" --all 2>"$tmpd/mixed-err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "dir without a new-format report should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/mixed-err")" "2 legacy report(s) ignored in $d" "list-findings should count only old-format names"
assert_not_contains "$(cat "$tmpd/mixed-err")" "rename" "list-findings stderr must not instruct a rename"
assert_not_contains "$out" "LEGACY ALPHA BODY" "old-format body must not be listed"
assert_not_contains "$out" "LEGACY BETA BODY" "old-format body must not be listed"
listing "$d" "$tmpd/mixed-after"
cmp -s "$tmpd/mixed-before" "$tmpd/mixed-after" || fail "list-findings must not rename files"
[[ ! -e "$d/2025-01-01-alpha-001-REVIEW.md" ]] || fail "list-findings must not create a renamed alpha report"
[[ ! -e "$d/2025-01-02-beta-001-REVIEW.md" ]] || fail "list-findings must not create a renamed beta report"

# AC-003: 同じ並びに解決済みの新形式を足すと、cleanup はそれだけ消し、rename しない
write_report "$d/2025-01-03-current-001-REVIEW.md" fixed "NEW FORMAT BODY"
mkdir -p "$tmpd/retrospecives"
cat >"$tmpd/retrospecives/2025-01-03-current-RETRO.md" <<'EOF'
---
slug: "current"
session_date: 2025-01-03
---
EOF
listing "$d" "$tmpd/cleanup-before"

set +e
out="$("$CR" "$d" --apply 2>"$tmpd/cleanup-err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "cleanup of a resolved new-format report should exit 0 (got $ec)"
assert_contains "$(cat "$tmpd/cleanup-err")" "2 legacy report(s) ignored in $d" "cleanup should count only old-format names"
assert_not_contains "$(cat "$tmpd/cleanup-err")" "rename" "cleanup stderr must not instruct a rename"
assert_contains "$out" "2025-01-03-current-001-REVIEW.md" "resolved new-format report is the delete candidate"
[[ ! -e "$d/2025-01-03-current-001-REVIEW.md" ]] || fail "resolved new-format report should be deleted"
[[ -f "$d/2025-01-01-REVIEW-alpha-001.md" ]] || fail "legacy alpha must stay"
[[ -f "$d/2025-01-02-REVIEW-beta-001.md" ]] || fail "legacy beta must stay"
[[ -f "$d/notes-REVIEW-bar.md" ]] || fail "unrelated file must stay"
[[ ! -e "$d/2025-01-01-alpha-001-REVIEW.md" ]] || fail "cleanup must not rename alpha"
[[ ! -e "$d/2025-01-02-beta-001-REVIEW.md" ]] || fail "cleanup must not rename beta"
grep -qxF '2025-01-01-REVIEW-alpha-001.md' "$tmpd/cleanup-before"
grep -qxF '2025-01-02-REVIEW-beta-001.md' "$tmpd/cleanup-before"
grep -qxF 'notes-REVIEW-bar.md' "$tmpd/cleanup-before"

# AC-004: 旧形式だけ。探索せず、件数を出し、削除もリネームもしない
d="$tmpd/legacy-only"
mkdir -p "$d"
write_report "$d/2025-01-04-REVIEW-gamma-001.md" open "LEGACY ONLY BODY"

set +e
out="$("$LF" "$d" --all 2>"$tmpd/only-err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "old-format-only dir should exit 1 (got $ec)"
[[ -z "$out" ]] || fail "old-format-only dir should not list a body"
assert_contains "$(cat "$tmpd/only-err")" "1 legacy report(s) ignored in $d" "old-format-only dir should count the ignored report"
assert_contains "$(cat "$tmpd/only-err")" "no *-REVIEW.md" "old-format-only dir reports no reviews"
assert_not_contains "$(cat "$tmpd/only-err")" "rename" "old-format-only stderr must not instruct a rename"

set +e
"$CR" "$d" --apply >"$tmpd/only-cleanup-out" 2>"$tmpd/only-cleanup-err"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "cleanup of an old-format-only dir should exit 0 (got $ec)"
assert_contains "$(cat "$tmpd/only-cleanup-err")" "1 legacy report(s) ignored in $d" "cleanup should count the ignored report"
assert_not_contains "$(cat "$tmpd/only-cleanup-err")" "rename" "cleanup of an old-format-only dir must not instruct a rename"
[[ -f "$d/2025-01-04-REVIEW-gamma-001.md" ]] || fail "cleanup must not delete an old-format report"
[[ ! -e "$d/2025-01-04-gamma-001-REVIEW.md" ]] || fail "cleanup must not rename an old-format report"
assert_contains "$(cat "$d/2025-01-04-REVIEW-gamma-001.md")" "LEGACY ONLY BODY" "old-format content must stay"

echo "test-legacy-migrate: OK"
