#!/usr/bin/env bash
# fix-retro-start-date.sh の回帰テスト（integration）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FX="$ROOT/skills/ichy-retrospective/scripts/fix-retro-start-date.sh"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-fix-retro-start-date: FAIL: $*" >&2
  exit 1
}
has() { [[ "$1" == *"$2"* ]] || fail "$3 (missing [$2] in [$1])"; }
hasnt() { [[ "$1" != *"$2"* ]] || fail "$3 (unexpected [$2])"; }

run() { # sets out / err / ec
  set +e
  out="$("$@" 2>"$tmpd/err")"
  ec=$?
  set -e
  err="$(cat "$tmpd/err")"
}

mkproj() { # <name> -> sets d s r
  d="$tmpd/$1"
  s="$d/.pistack/sessions"
  r="$d/.pistack/retrospecives"
  mkdir -p "$s" "$r"
}
mk() { # <file> [status]
  printf '%s\n' '---' "status: ${2:-done}" '---' >"$1"
}
snap() { (cd "$1" && find . -type f | LC_ALL=C sort | while read -r f; do printf '%s %s\n' "$f" "$(cksum <"$f")"; done); }

# AC-001 の形のセッション。
mk_x() {
  mkproj "$1"
  mk "$s/2026-12-12-x-001-ASK.md" done
  mk "$s/2026-12-12-x-002-SPEC.md" implemented
  mk "$s/2026-12-12-x-003-SPEC.md" implemented
  mk "$s/2026-12-13-x-004-REVIEW.md" fixed
  mk "$s/2026-12-13-x-005-SPEC.md" implemented
  mk "$s/2026-12-13-x-006-REVIEW.md" fixed
}
old_retro() { # <path> [eol]
  local eol="${2:-}"
  {
    printf -- '---%s\n' "$eol"
    printf 'title: "x"%s\n' "$eol"
    printf 'slug: "x"%s\n' "$eol"
    printf 'session_date: 2026-12-13%s\n' "$eol"
    printf 'date: 2026-12-13%s\n' "$eol"
    printf 'session_id: "x/2026-12-13/4"%s\n' "$eol"
    printf 'sessions:%s\n' "$eol"
    printf '  - "x/2026-12-13/4"%s\n' "$eol"
    printf 'status: draft%s\n' "$eol"
    printf -- '---%s\n' "$eol"
    printf '%s\n' "$eol"
    printf '# RETRO: x%s\n' "$eol"
    printf '%s\n' "$eol"
    printf '## 対象セッション%s\n' "$eol"
    printf '%s\n' "$eol"
    printf -- '- slug: x%s\n' "$eol"
    printf -- '- セッション開始日: 2026-12-13%s\n' "$eol"
    printf '%s\n' "$eol"
    printf '## 決定と理由%s\n' "$eol"
    printf '%s\n' "$eol"
    printf '### D-001 手書き%s\n' "$eol"
    printf '%s\n' "$eol"
    printf -- '- 背景: b%s\n' "$eol"
  } >"$1"
}

# --- AC-001 / AC-002: new-retro-file.sh は最古日付を記録する ---
mk_x p1
for t in 2026-12-12-x-002-SPEC.md 2026-12-13-x-005-SPEC.md 2026-12-13-x-006-REVIEW.md; do
  run "$NR" "$s/$t"
  [[ "$out" == "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-002 path for $t (got $out)"
done
[[ ! -e "$r/2026-12-13-x-RETRO.md" ]] || fail "AC-001 no later-dated RETRO"
has "$(cat "$r/2026-12-12-x-RETRO.md")" 'session_id: "x/2026-12-12/2"' "AC-001 session_id"
has "$(cat "$r/2026-12-12-x-RETRO.md")" '- セッション開始日: 2026-12-12' "AC-001 body date"
has "$err" 'skip (exists)' "AC-002 skip"

# --- AC-005: 遡及修正 ---
mk_x p5
old_retro "$r/2026-12-13-x-RETRO.md"
before="$(snap "$d/.pistack/retrospecives")"
run "$FX" "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 3 ]] || fail "AC-005a exit 3 (got $ec)"
[[ "$out" == "$r/2026-12-13-x-RETRO.md" ]] || fail "AC-005a stdout"
has "$err" 'undistilled: x: 3 file(s) dated 2026-12-12 are not distilled in the RETRO; distill them, then rerun with --distilled' "AC-005a"
has "$err" 'next-decision: D-002' "AC-005a next-decision"
[[ "$(snap "$d/.pistack/retrospecives")" == "$before" ]] || fail "AC-005a RETRO must be unchanged"
cp "$r/2026-12-13-x-RETRO.md" "$tmpd/orig.md"
printf '%s\n' '- 蒸留の行' >>"$r/2026-12-13-x-RETRO.md"
cp "$r/2026-12-13-x-RETRO.md" "$tmpd/pre.md"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-005b exit 0 (got $ec: $err)"
[[ "$out" == "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-005b stdout (got $out)"
[[ ! -e "$r/2026-12-13-x-RETRO.md" ]] || fail "AC-005b old name removed"
has "$err" 'fix: x: 2026-12-13 -> 2026-12-12:' "AC-005b fix line"
new="$(cat "$r/2026-12-12-x-RETRO.md")"
has "$new" 'session_date: 2026-12-12' "AC-005b session_date"
has "$new" 'session_id: "x/2026-12-12/2"' "AC-005b session_id"
has "$new" $'sessions:\n  - "x/2026-12-12/2"\nstatus' "AC-005b sessions"
has "$new" '- セッション開始日: 2026-12-12' "AC-005b body"
[[ "$(stat -c '%a' "$r/2026-12-12-x-RETRO.md")" == "600" ]] || fail "AC-005b mode"
# AC-005c
filt() { grep -v -e '^session_date:' -e '^session_id:' -e '^sessions:' -e '^  - "x/' -e '^- セッション開始日:' -e '^- 追記したセッションの開始日:' "$1"; }
[[ -z "$(diff <(filt "$tmpd/pre.md") <(filt "$r/2026-12-12-x-RETRO.md"))" ]] || fail "AC-005c other lines differ"
[[ "$(grep -o '^[a-z_]*:' "$tmpd/pre.md")" == "$(grep -o '^[a-z_]*:' "$r/2026-12-12-x-RETRO.md")" ]] || fail "AC-005c key order"
has "$new" '### D-001 手書き' "AC-005c hand written decision"
has "$new" '- 蒸留の行' "AC-005c distilled line"

# --- AC-006: 冪等 ---
cp "$r/2026-12-12-x-RETRO.md" "$tmpd/fixed.md"
for args in "--distilled $s/2026-12-12-x-002-SPEC.md" "$s/2026-12-13-x-005-SPEC.md"; do
  # shellcheck disable=SC2086
  run "$FX" $args
  [[ "$ec" -eq 0 ]] || fail "AC-006 exit 0"
  has "$err" 'ok (matches):' "AC-006"
  cmp -s "$tmpd/fixed.md" "$r/2026-12-12-x-RETRO.md" || fail "AC-006 bytes"
done

# --- AC-009 / AC-017 / AC-010: cleanup ---
mk_x p9
old_retro "$r/2026-12-13-x-RETRO.md"
run "$CR" "$s" --apply
has "$err$out" 'nothing to delete' "AC-009 nothing deleted"
hasnt "$out" 'no RETRO for this session' "AC-009 reason"
[[ "$(grep -c 'RETRO date mismatch (retro=2026-12-13 session=2026-12-12); run fix-retro-start-date.sh' <<<"$out")" -eq 6 ]] || fail "AC-009 all six rows are mismatch"
fixline="$(grep '^fix: ' <<<"$out")"
[[ "$(wc -l <<<"$fixline")" -eq 1 ]] || fail "AC-009 one fix line"
has "$fixline" "fix: x: RETRO start date 2026-12-13 -> 2026-12-12: bash $ROOT/skills/ichy-retrospective/scripts/fix-retro-start-date.sh $s/2026-12-12-x-002-SPEC.md" "AC-009 fix path"
hasnt "$fixline" '--distilled' "AC-009 no --distilled"
run "$CR" "$s" --porcelain
hasnt "$out" 'fix:' "AC-009 porcelain stdout"
has "$err" 'fix: x:' "AC-009 porcelain stderr"
# AC-017: fix コマンドを叩いても消えない
cmdline="${fixline#*: bash }"
run bash $cmdline
[[ "$ec" -eq 3 ]] || fail "AC-017 exit 3"
run "$CR" "$s" --apply
has "$out" 'RETRO date mismatch' "AC-017"
[[ -f "$s/2026-12-12-x-002-SPEC.md" ]] || fail "AC-017 files stay"
# AC-010
printf '%s\n' '- 蒸留' >>"$r/2026-12-13-x-RETRO.md"
run bash ${cmdline% *} --distilled "${cmdline##* }"
[[ "$ec" -eq 0 ]] || fail "AC-010 fix exit ($err)"
run "$CR" "$s" --apply
has "$out" 'deleted 6 file(s)' "AC-010 deleted"
[[ -f "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-010 RETRO stays"
# retro -> cleanup（修正なし）
mk_x p10
"$NR" "$s/2026-12-13-x-006-REVIEW.md" >/dev/null 2>&1
run "$CR" "$s" --apply
has "$out" 'deleted 6 file(s)' "AC-010 new RETRO deletes at once"

# --- AC-007 ---
mk_x p7
cat >"$r/2026-11-01-x-RETRO.md" <<'EOF'
---
title: "x"
slug: "x"
session_date: 2026-11-01
date: 2026-12-13
session_id: "x/2026-11-01/1"
sessions:
  - "x/2026-11-01/1"
  - "x/2026-12-13/4"
  - "x/2026-12-13/5"
  - "x/2026-12-20/9"
status: draft
---

## 対象セッション

- slug: x
- セッション開始日: 2026-11-01
- 追記したセッションの開始日: 2026-12-13
- 追記したセッションの開始日: 2026-12-13
- 追記したセッションの開始日: 2026-12-20
EOF
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-007 exit ($err)"
n="$(cat "$r/2026-11-01-x-RETRO.md")"
has "$n" $'sessions:\n  - "x/2026-11-01/1"\n  - "x/2026-12-12/2"\n  - "x/2026-12-20/9"\n' "AC-007 sessions"
has "$n" 'session_date: 2026-11-01' "AC-007 session_date unchanged"
[[ "$(grep -c '追記したセッションの開始日: 2026-12-12' <<<"$n")" -eq 1 ]] || fail "AC-007 dedup"
has "$n" '追記したセッションの開始日: 2026-12-20' "AC-007 later kept"

# --- AC-008 ---
mk_x p8a
run "$FX" "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-008a"
has "$err" 'no RETRO for slug: x; run new-retro-file.sh first' "AC-008a"
mk_x p8d
sed '/^date:/d' <(old_retro /dev/stdout) >"$r/2026-12-13-x-RETRO.md"
before="$(snap "$d/.pistack")"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-008d"
has "$err" 'no date in RETRO frontmatter' "AC-008d"
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-008d unchanged"
mk_x p8c
old_retro "$r/2026-12-13-x-RETRO.md"
echo other >"$r/2026-12-12-x-RETRO.md"
before="$(snap "$d/.pistack")"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-008c (got $ec: $err)"
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-008c unchanged"
[[ -z "$(find "$r" -name '.fix.*')" ]] || fail "AC-008 temp left"
run "$FX"
[[ "$ec" -eq 2 ]] || fail "AC-008 no args"
run "$FX" --bogus x
[[ "$ec" -eq 2 ]] || fail "AC-008 unknown option"
mkdir -p "$tmpd/out"
mk "$tmpd/out/2026-12-12-x-001-SPEC.md"
run "$FX" "$tmpd/out/2026-12-12-x-001-SPEC.md"
[[ "$ec" -eq 1 ]] || fail "AC-008 outside .pistack/sessions"
run "$FX" -h
[[ "$ec" -eq 0 ]] || fail "AC-015 -h"
has "$err" '--distilled' "AC-015 usage"
has "$err" '3' "AC-015 usage exit 3"

# --- AC-018 ---
mk_y() { # <retro sessions...>
  mkproj "$1"
  mk "$s/2025-01-01-y-001-SPEC.md" implemented
  mk "$s/2025-01-02-y-002-SPEC.md" implemented
  mk "$s/2025-01-03-y-003-SPEC.md" implemented
  mk "$s/2025-01-03-y-004-REVIEW.md" fixed
}
y_retro() { # <retro file> <session_date> <ids...>
  local f="$1" sd="$2"
  shift 2
  {
    echo '---'
    echo 'title: "y"'
    echo 'slug: "y"'
    echo "session_date: $sd"
    echo 'date: 2025-01-02'
    echo "session_id: \"$1\""
    echo 'sessions:'
    for i in "$@"; do echo "  - \"$i\""; done
    echo 'status: draft'
    echo '---'
    echo
    echo '## 対象セッション'
    echo
    echo "- セッション開始日: $sd"
  } >"$f"
}
mk_y y1
y_retro "$r/2025-01-04-y-RETRO.md" 2025-01-04 y/2025-01-04/9
before="$(snap "$d/.pistack")"
run "$FX" --distilled "$s/2025-01-03-y-004-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-018a"
has "$err" 'no recorded start date to move (session=2025-01-01)' "AC-018a"
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-018a unchanged"
run "$CR" "$s"
has "$out" 'no RETRO for this session; run ichy-retrospective first' "AC-018a cleanup"
hasnt "$out" 'fix:' "AC-018a no fix line"
mk_y y2
y_retro "$r/2025-01-02-y-RETRO.md" 2025-01-02 y/2025-01-02/2
run "$CR" "$s"
has "$out" 'RETRO date mismatch (retro=2025-01-02 session=2025-01-01)' "AC-018b cleanup"
run "$FX" "$s/2025-01-03-y-004-REVIEW.md"
[[ "$ec" -eq 3 ]] || fail "AC-018b exit 3"
has "$err" 'undistilled: y: 1 file(s) dated 2025-01-01' "AC-018b"
run "$FX" --distilled "$s/2025-01-03-y-004-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-018b rewrite"
has "$(cat "$r/2025-01-01-y-RETRO.md")" $'sessions:\n  - "y/2025-01-01/1"\n' "AC-018b"
mk_y y3
y_retro "$r/2025-01-03-y-RETRO.md" 2025-01-03 y/2025-01-03/3
run "$CR" "$s"
has "$out" 'retro=2025-01-03' "AC-018c cleanup"
run "$FX" --distilled "$s/2025-01-03-y-004-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-018c"
mk_y y4
y_retro "$r/2024-12-01-y-RETRO.md" 2024-12-01 y/2024-12-01/1 y/2025-01-02/2 y/2025-01-03/3 y/2025-01-04/9
run "$CR" "$s"
has "$out" 'retro=2025-01-02' "AC-018d cleanup"
run "$FX" --distilled "$s/2025-01-03-y-004-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-018d"
has "$(cat "$r/2024-12-01-y-RETRO.md")" $'  - "y/2024-12-01/1"\n  - "y/2025-01-01/1"\n  - "y/2025-01-04/9"\n' "AC-018d"

# --- AC-019 ---
mk_x p19a
old_retro "$r/2026-12-13-x-RETRO.md" $'\r'
cp "$r/2026-12-13-x-RETRO.md" "$tmpd/crlf.md"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-019a ($err)"
f="$r/2026-12-12-x-RETRO.md"
[[ "$(grep -c $'\r$' "$f")" -eq "$(wc -l <"$f")" ]] || fail "AC-019a every line keeps CR"
mk_x p19b
cat >"$r/2026-12-13-x-RETRO.md" <<'EOF'
---
title: "x"
slug: "x"
session_date: 2026-12-13
date: 2026-12-13
status: draft
---

## 対象セッション

- セッション開始日: 2026-12-13
EOF
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "AC-019b ($err)"
has "$(cat "$r/2026-12-12-x-RETRO.md")" $'session_date: 2026-12-12\nsession_id: "x/2026-12-12/2"\nsessions:\n  - "x/2026-12-12/2"\ndate: 2026-12-13\nstatus' "AC-019b"

# --- AC-020 ---
mk_x p20a
old_retro "$r/2026-12-13-x-RETRO.md"
cat >"$r/2026-11-01-x-RETRO.md" <<'EOF'
---
slug: "x"
session_date: 2026-11-01
date: 2026-11-01
session_id: "x/2026-11-01/1"
sessions:
  - "x/2026-11-01/1"
---
EOF
cp "$r/2026-11-01-x-RETRO.md" "$tmpd/prev.md"
run "$FX" "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 3 ]] || fail "AC-020a exit 3"
has "$err" 'undistilled: x: 3 file(s) dated 2026-12-12' "AC-020a"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 && -f "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-020a fix"
cmp -s "$tmpd/prev.md" "$r/2026-11-01-x-RETRO.md" || fail "AC-020a other RETRO unchanged"
mk_y y5
y_retro "$r/2025-01-02-y-RETRO.md" 2025-01-02 y/2025-01-02/2
y_retro "$r/2025-01-03-y-RETRO.md" 2025-01-03 y/2025-01-03/3
before="$(snap "$d/.pistack")"
for flag in "" "--distilled"; do
  if [[ -n "$flag" ]]; then run "$FX" "$flag" "$s/2025-01-03-y-004-REVIEW.md"; else run "$FX" "$s/2025-01-03-y-004-REVIEW.md"; fi
  [[ "$ec" -eq 1 ]] || fail "AC-020b exit 1"
  has "$err" 'undistilled: y: 1 file(s) dated 2025-01-01' "AC-020b"
  has "$err" 'multiple RETROs record a moved start date for slug: y; run ichy-retrospective to merge them' "AC-020b"
  hasnt "$err" 'new-retro-file.sh' "AC-020b"
done
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-020b unchanged"
mk_x p20c
old_retro "$r/2026-12-13-x-RETRO.md"
cat >"$r/2026-12-12-x-RETRO.md" <<'EOF'
---
slug: "x"
session_date: 2026-12-12
date: 2026-12-13
session_id: "x/2026-12-12/2"
sessions:
  - "x/2026-12-12/2"
---
EOF
before="$(snap "$d/.pistack")"
run "$FX" "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 && "$out" == "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-020c"
has "$err" 'ok (matches):' "AC-020c"
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-020c unchanged"

# --- R-001: 種類をまたぐ本文の重複除去 ---
mk_x p7x
cat >"$r/2026-12-13-x-RETRO.md" <<'EOF'
---
title: "x"
slug: "x"
session_date: 2026-12-13
date: 2026-12-13
session_id: "x/2026-12-13/4"
sessions:
  - "x/2026-12-13/4"
  - "x/2026-12-13/5"
status: draft
---

## 対象セッション

- slug: x
- セッション開始日: 2026-12-13
- 追記したセッションの開始日: 2026-12-13
EOF
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 0 ]] || fail "R-001 exit ($err)"
n="$(cat "$r/2026-12-12-x-RETRO.md")"
[[ "$(grep -c '^- セッション開始日: 2026-12-12' <<<"$n")" -eq 1 ]] || fail "R-001 start line"
[[ "$(grep -c '追記したセッションの開始日' <<<"$n")" -eq 0 ]] || fail "R-001 appended line dropped"

# --- AC-011: 既存の KEEP 理由が mismatch に優先する ---
mm_expect() { # <label> <expected reason fragment> [cleanup args]
  local label="$1" frag="$2"
  shift 2
  run "$CR" "$s" "$@"
  has "$out" "$frag" "AC-011 $label"
  hasnt "$out" 'RETRO date mismatch' "AC-011 $label not mismatch"
  hasnt "$out" 'fix:' "AC-011 $label no fix line"
}
mk_x p11a
old_retro "$r/2026-12-13-x-RETRO.md"
printf '%s\n' '---' 'status: open' '---' '' '## 指摘事項' '' '### R-001 [high] t' '- 場所: a:1' '- 問題: p' '- 状態: open' '' '## テスト / UAT' >"$s/2026-12-13-x-007-REVIEW.md"
mm_expect "unresolved REVIEW" 'unresolved'
mk_x p11b
old_retro "$r/2026-12-13-x-RETRO.md"
mk "$s/2026-12-13-x-007-ASK.md" in-progress
mm_expect "ASK not done" 'ASK not done'
mk_x p11c
old_retro "$r/2026-12-13-x-RETRO.md"
mk "$s/2026-12-14-x-007-SPEC.md" draft
mm_expect "newer SPEC" 'pending review'
mk_x p11d
old_retro "$r/2026-12-13-x-RETRO.md"
run "$CR" "$s" --keep-latest
has "$out" '(--keep-latest)' "AC-011 keep-latest reason"
mk_x p11e
old_retro "$r/2026-12-13-x-RETRO.md"
mk "$s/2026-12-13-x-007-SPEC.md" superseded
run "$CR" "$s" --keep-superseded
has "$out" 'superseded; kept by --keep-superseded' "AC-011 keep-superseded reason"

# --- AC-009: porcelain 第5列 ---
mk_x p9p
old_retro "$r/2026-12-13-x-RETRO.md"
run "$CR" "$s" --porcelain
cols="$(awk -F'\t' '$1=="KEEP"{print $5}' <<<"$out" | sort -u)"
[[ "$cols" == 'RETRO date mismatch (retro=2026-12-13 session=2026-12-12); run fix-retro-start-date.sh' ]] || fail "AC-009 porcelain col5 ($cols)"

# --- AC-008: symlink ---
mk_x p8s1
old_retro "$r/2026-12-13-x-RETRO.md"
mv "$r" "$d/.pistack/real-retro"
ln -s real-retro "$r"
before="$(snap "$d/.pistack")"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-008 symlink dir exit ($ec)"
has "$err" 'refusing symlink' "AC-008 symlink dir"
[[ "$(snap "$d/.pistack")" == "$before" ]] || fail "AC-008 symlink dir unchanged"
mk_x p8s2
old_retro "$tmpd/real.md"
ln -s "$tmpd/real.md" "$r/2026-12-13-x-RETRO.md"
run "$FX" --distilled "$s/2026-12-13-x-006-REVIEW.md"
[[ "$ec" -eq 1 ]] || fail "AC-008 symlink retro exit ($ec: $err)"
has "$err" 'refusing symlink' "AC-008 symlink retro"
[[ -L "$r/2026-12-13-x-RETRO.md" && ! -e "$r/2026-12-12-x-RETRO.md" ]] || fail "AC-008 symlink retro unchanged"

# --- AC-012(e): ASK だけが後の日付 ---
mkproj p12e
mk "$s/2025-01-01-z-001-SPEC.md" implemented
mk "$s/2025-01-01-z-002-REVIEW.md" fixed
mk "$s/2025-01-02-z-003-ASK.md" done
printf '%s\n' '---' 'slug: "z"' 'session_date: 2025-01-02' 'session_id: "z/2025-01-02/3"' 'sessions:' '  - "z/2025-01-02/3"' '---' >"$r/2025-01-02-z-RETRO.md"
run "$CR" "$s"
has "$out" 'no RETRO for this session' "AC-012e reason"
hasnt "$out" 'fix:' "AC-012e no fix line"

echo "test-fix-retro-start-date: OK"
