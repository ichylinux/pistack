#!/usr/bin/env bash
# new-retro-file.sh --porcelain / next-decision と retro-slugs.sh。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
RS="$ROOT/skills/ichy-retrospective/scripts/retro-slugs.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-retro-porcelain: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

session() { # <dir> <date> <slug> <title>
  printf -- '---\ntitle: "%s"\nstatus: implemented\n---\n\n# SPEC\n' "$4" >"$1/$2-$3-001-SPEC.md"
  printf -- '---\nstatus: fixed\n---\n\n### R-001 [high] x\n\n- 状態: fixed\n' >"$1/$2-$3-002-REVIEW.md"
}

d="$tmpd/proj"
s="$d/.pistack/sessions"
mkdir -p "$s"
session "$s" 2025-01-01 demo "Demo"
r="$d/.pistack/retrospecives/2025-01-01-demo-RETRO.md"

# created
out="$("$NR" "$s/2025-01-01-demo-001-SPEC.md" --porcelain)"
assert_eq "$out" $'status=created\tslug=demo\tpath='"$r" "created line"

# skipped
out="$("$NR" "$s/2025-01-01-demo-001-SPEC.md" --porcelain 2>/dev/null)"
assert_eq "$out" $'status=skipped\tslug=demo\tpath='"$r" "skipped line"

# appended: フェンス内の ### D-099 は数えず、フェンスの外の最大 + 1。
python3 - "$r" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
extra = "### D-001 one\n\n- 理由: a\n\n### D-007 seven\n\n- 理由: b\n\n```markdown\n### D-099 example\n```\n\n"
s = s.replace("### D-001 <決定の一行>\n", extra, 1)
open(p, "w", encoding="utf-8").write(s)
PY
rm -f "$s/2025-01-01-demo-"*
session "$s" 2025-02-02 demo "Demo"
out="$("$NR" "$s/2025-02-02-demo-001-SPEC.md" --porcelain 2>"$tmpd/append.err")"
assert_eq "$out" $'status=appended\tslug=demo\tpath='"$r"$'\tnext_decision=D-008' "appended line"
grep -qx 'next-decision: D-008' "$tmpd/append.err" || fail "append stderr should give next-decision: $(cat "$tmpd/append.err")"
grep -qx "append: $r" "$tmpd/append.err" || fail "append stderr keeps the append line"

# --porcelain なしは従来どおりパスだけ（next-decision は stderr）。
session "$s" 2025-03-03 demo "Demo"
out="$("$NR" "$s/2025-03-03-demo-001-SPEC.md" 2>"$tmpd/plain.err")"
assert_eq "$out" "$r" "plain stdout is the path"
grep -q '^next-decision: D-' "$tmpd/plain.err" || fail "plain append should print next-decision"

# --- retro-slugs.sh ------------------------------------------------------------
mkdir -p "$s/../retrospecives"
other="$d/.pistack/retrospecives/2025-01-01-other-RETRO.md"
printf -- '---\nslug: "other"\n---\n' >"$other"
skipped_only="$d/.pistack/retrospecives/2025-01-01-skip-RETRO.md"
printf -- '---\nslug: "skip"\n---\n' >"$skipped_only"
lines="$(printf '%s\n' \
  "RETRO: status=appended	slug=demo	path=$r	next_decision=D-009" \
  "status=created	slug=other	path=$other" \
  "RETRO: status=skipped	slug=skip	path=$skipped_only" \
  "status=created	slug=gone	path=$d/missing-RETRO.md" \
  "status=created	slug=demo	path=$r")"
got="$(printf '%s\n' "$lines" | bash "$RS" --status created,appended)"
assert_eq "$got" "$(printf '%s\n' demo other)" "created and appended slugs, skipped and missing dropped, no duplicates"
got="$(bash "$RS" --status skipped "status=skipped	slug=skip	path=$skipped_only")"
assert_eq "$got" "skip" "line arguments"
set +e
bash "$RS" >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 2 "usage"

echo "test-retro-porcelain: OK"
