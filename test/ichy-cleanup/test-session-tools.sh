#!/usr/bin/env bash
# review-state.sh / latest-session-file.sh / session-slug.sh / session-scope.sh /
# cleanup-reviews.sh --porcelain の契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-cleanup/scripts"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
unset CURSOR_SESSION_ID PI_SESSION_ID || true

fail() {
  echo "test-session-tools: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

# review <path> <status> <block>...  block = "R-001|high|open"
review() {
  local path="$1" st="$2" b id sev state
  shift 2
  mkdir -p "$(dirname "$path")"
  {
    printf -- '---\ntitle: "t"\nseverity: { critical: 0, high: 0, medium: 0 }\nstatus: %s\nsupersedes: []\n---\n\n# REVIEW\n\n## 指摘事項\n\n' "$st"
    for b in "$@"; do
      IFS='|' read -r id sev state <<<"$b"
      printf '### %s [%s] title %s\n- 場所: a.sh:1\n- 問題: p\n- 状態: %s\n\n' "$id" "$sev" "$id" "$state"
    done
    printf '## 対応ログ\n'
  } >"$path"
}

# --- review-state.sh ----------------------------------------------------------

d="$tmpd/state"
review "$d/q.md" open 'R-001|medium|question'
assert_eq "$(bash "$S/review-state.sh" "$d/q.md")" $'state=question\tmust_fix=0\tquestion=1\tregression=0' "question only"
review "$d/r.md" open 'R-001|high|open' 'R-002|medium|regression'
assert_eq "$(bash "$S/review-state.sh" "$d/r.md" | cut -f1)" "state=regression" "regression wins over must-fix"
review "$d/m.md" partial 'R-001|high|fixed' 'R-002|medium|open' 'R-003|medium|question'
assert_eq "$(bash "$S/review-state.sh" "$d/m.md")" $'state=must-fix\tmust_fix=1\tquestion=1\tregression=0' "must-fix before question"
review "$d/ok.md" fixed 'R-001|high|fixed' 'R-002|medium|wontfix'
assert_eq "$(bash "$S/review-state.sh" "$d/ok.md" | cut -f1)" "state=resolved" "all closed"
review "$d/low.md" partial 'R-001|low|open' 'R-002|info|open'
assert_eq "$(bash "$S/review-state.sh" "$d/low.md" | cut -f1)" "state=resolved" "open low/info do not block"
printf -- '---\nstatus: ok\n---\n\n## 指摘事項\n\nなし\n' >"$d/none.md"
assert_eq "$(bash "$S/review-state.sh" "$d/none.md" | cut -f1)" "state=resolved" "no findings"
review "$d/broken.md" open 'R-001|high|fixed'
printf '<!-- not closed\n' >>"$d/broken.md"
assert_eq "$(bash "$S/review-state.sh" "$d/broken.md" | cut -f1)" "state=unclosed" "unclosed comment"
set +e
bash "$S/review-state.sh" "$d/missing.md" >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 1 "missing report"

# --- latest-session-file.sh ---------------------------------------------------

d="$tmpd/latest/.pistack/sessions"
review "$d/2026-01-01-alpha-002-REVIEW.md" superseded 'R-001|high|fixed'
review "$d/2026-01-01-alpha-003-REVIEW.md" fixed 'R-001|high|fixed'
review "$d/2026-01-02-beta-009-REVIEW.md" open 'R-001|high|open'
printf -- '---\nstatus: draft\n---\n' >"$d/2026-01-01-alpha-001-SPEC.md"
# 002 を最も新しい mtime にしても、NNN の新しい 003 を返す。
touch -t 202601010000 "$d/2026-01-01-alpha-003-REVIEW.md"
touch -t 202612310000 "$d/2026-01-01-alpha-002-REVIEW.md"
got="$(cd "$tmpd/latest" && bash "$S/latest-session-file.sh" --slug alpha)"
assert_eq "$got" "$(cd "$d" && pwd -P)/2026-01-01-alpha-003-REVIEW.md" "newest REVIEW by NNN, not mtime"
got="$(bash "$S/latest-session-file.sh" --slug alpha --kind SPEC "$d")"
assert_eq "${got##*/}" "2026-01-01-alpha-001-SPEC.md" "kind SPEC"
got="$(bash "$S/latest-session-file.sh" --slug beta "$d")"
assert_eq "${got##*/}" "2026-01-02-beta-009-REVIEW.md" "other slug does not mix in"
mv "$d/2026-01-01-alpha-003-REVIEW.md" "$tmpd/away.md"
set +e
bash "$S/latest-session-file.sh" --slug alpha "$d" >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 1 "superseded is skipped by default"
got="$(bash "$S/latest-session-file.sh" --slug alpha --include-superseded "$d")"
assert_eq "${got##*/}" "2026-01-01-alpha-002-REVIEW.md" "include superseded"

# --- session-slug.sh と各作成スクリプト・claim の slug が一致する ----------------

titles=(
  'API 改修: Phase2'
  'Mixed  Case   Spaces'
  'a/b\c*d?e"f<g>h|i'
  'これは四十一文字を超える日本語のタイトルでスラグの切り捨てを確かめるための長い題名です'
)
i=0
for t in "${titles[@]}"; do
  i=$((i + 1))
  w="$tmpd/slug-$i"
  mkdir -p "$w"
  want="$(bash "$S/session-slug.sh" "$t")"
  r="$(cd "$w" && bash "$ROOT/skills/ichy-review/scripts/new-review-file.sh" "$t")"
  sp="$(cd "$w" && bash "$ROOT/skills/ichy-execute/scripts/new-spec-file.sh" "$t" 2>/dev/null)"
  a="$(cd "$w" && bash "$ROOT/skills/ichy-ask/scripts/new-ask-file.sh" "$t")"
  for f in "$r" "$sp" "$a"; do
    base="${f##*/}"
    [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC|ASK)\.md$ ]] || fail "bad name: $base"
    assert_eq "${BASH_REMATCH[1]}" "$want" "slug of $base for [$t]"
  done
  c="$(cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/session-claim.sh" acquire --title "$t")"
  assert_eq "$(basename "$c" .claim)" "$want" "claim slug for [$t]"
  (cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/session-claim.sh" release --title "$t" >/dev/null)
done
assert_eq "$(bash "$S/session-slug.sh" 'API 改修: Phase2')" "api-改修-phase2" "normalized slug"
set +e
bash "$S/session-slug.sh" >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 2 "session-slug usage"

# --- session-scope.sh ---------------------------------------------------------

w="$tmpd/scope"
mkdir -p "$w/src" "$w/.pistack/sessions"
git -C "$w" init -q
printf 'a\n' >"$w/src/a.ts"
printf 'b\n' >"$w/src/b.ts"
git -C "$w" add -A
git -C "$w" -c user.email=t@example.com -c user.name=t commit -qm base
review "$w/.pistack/sessions/2026-01-01-sa-002-REVIEW.md" open 'R-001|high|open'
sed -i.bak 's#- 場所: a.sh:1#- 場所: src/a.ts:10#' "$w/.pistack/sessions/2026-01-01-sa-002-REVIEW.md"
rm -f "$w/.pistack/sessions/2026-01-01-sa-002-REVIEW.md.bak"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'n\n' >"$w/src/new.ts"
got="$(cd "$w" && bash "$S/session-scope.sh" --slug sa | sort)"
want="$(printf '%s\n' \
  $'in\t.pistack/sessions/2026-01-01-sa-002-REVIEW.md' \
  $'in\tsrc/a.ts' \
  $'out\tsrc/b.ts' \
  $'out\tsrc/new.ts' | sort)"
assert_eq "$got" "$want" "session scope in/out"

# --- cleanup-reviews.sh --porcelain -------------------------------------------

w="$tmpd/porc"
mkdir -p "$w/.pistack/sessions"
review "$w/.pistack/sessions/2026-01-01-pa-001-REVIEW.md" open 'R-001|high|open'
got="$(cd "$w" && bash "$S/cleanup-reviews.sh" --porcelain 2>/dev/null)"
IFS=$'\t' read -r verb slug kind path reason <<<"$got"
assert_eq "$verb" "KEEP" "porcelain verb"
assert_eq "$slug" "pa" "porcelain slug"
assert_eq "$kind" "REVIEW" "porcelain kind"
assert_eq "${path##*/}" "2026-01-01-pa-001-REVIEW.md" "porcelain path"
[[ "$reason" == unresolved* ]] || fail "porcelain reason: [$reason]"
human="$(cd "$w" && bash "$S/cleanup-reviews.sh" 2>/dev/null | grep -c '^KEEP' || true)"
assert_eq "$human" 1 "plain output unchanged"

echo "test-session-tools: OK"
