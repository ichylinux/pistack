#!/usr/bin/env bash
# session-slug.sh が、作成スクリプト3つのファイル名の slug と、
# session-claim.sh acquire --title の claim 名と同じ slug を出すこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SS="$ROOT/skills/ichy-cleanup/scripts/session-slug.sh"
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
NA="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-claim.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-slug: FAIL: $*" >&2
  exit 1
}

slug_of_file() { # <path> <kind>
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-$2\.md$ ]] || fail "unexpected name: $base"
  printf '%s\n' "${BASH_REMATCH[1]}"
}

titles=(
  "API 改修: Phase2"
  "Login   Upper  CASE"
  'a/b\c*d?e"f<g>h|i'
  "  -lead and trail-  "
  "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
  ":::"
)

i=0
for title in "${titles[@]}"; do
  i=$((i + 1))
  work="$tmpd/w$i"
  mkdir -p "$work"
  want="$(bash "$SS" "$title")"
  [[ -n "$want" ]] || fail "empty slug for: $title"
  [[ "$(printf '%s\n' "$want" | wc -l)" -eq 1 ]] || fail "slug must be one line: $title"
  r="$(cd "$work" && bash "$NR" "$title")"
  s="$(cd "$work" && bash "$NS" "$title")"
  a="$(cd "$work" && bash "$NA" "$title")"
  [[ "$(slug_of_file "$r" REVIEW)" == "$want" ]] || fail "review slug differs for: $title"
  [[ "$(slug_of_file "$s" SPEC)" == "$want" ]] || fail "spec slug differs for: $title"
  [[ "$(slug_of_file "$a" ASK)" == "$want" ]] || fail "ask slug differs for: $title"
  claim="$(cd "$work" && ICHY_SESSION_STEAL=0 bash "$SC" acquire --title "$title")"
  [[ "${claim##*/}" == "$want.claim" ]] || fail "claim name differs for: $title ($claim)"
  (cd "$work" && bash "$SC" release --title "$title")
done

[[ "$(bash "$SS" "API 改修: Phase2")" == "api-改修-phase2" ]] || fail "upper case and colon are normalized"
[[ "$(bash "$SS" ":::")" == "untitled" ]] || fail "an empty slug becomes untitled"
long="$(bash "$SS" "${titles[4]}")"
[[ "$(printf '%s' "$long" | LC_ALL=C.UTF-8 wc -m)" -eq 40 ]] || fail "a long title is cut to 40 code points"

set +e
bash "$SS" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "no argument exits 2 (got $ec)"

grep -qF 'session-claim.sh acquire --title "<レビュータイトル>"' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must acquire a new title with --title"
grep -qF 'session-slug.sh' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must name session-slug.sh"

echo "test-session-slug: OK"
