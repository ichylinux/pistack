#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
FIXTURES="$(cd "$(dirname "$0")" && pwd)/fixtures"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-list-findings: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg"
}

# fixture: open finding
out="$("$LF" "$FIXTURES/open-one.md" --all)"
assert_contains "$out" $'R-001\thigh\topen\t' "open finding"

# indented 状態: fixed
out="$("$LF" "$FIXTURES/indented-fixed.md" --all)"
assert_contains "$out" $'R-001\thigh\tfixed\t' "indented state fixed"

out="$("$LF" "$FIXTURES/indented-fixed.md" --open)"
[[ -z "$out" ]] || fail "--open should omit fixed"

# 状態行なし → open
out="$("$LF" "$FIXTURES/no-state.md" --open)"
assert_contains "$out" $'R-001\tmedium\topen\t' "missing state defaults to open"

# question / wontfix 混在 → --open は open のみ
out="$("$LF" "$FIXTURES/mixed-states.md" --open)"
[[ "$(echo "$out" | wc -l)" -eq 1 ]] || fail "--open should list one open"
assert_contains "$out" "R-001" "open id only"
assert_not_contains "$out" "wontfix" "wontfix excluded from --open"

# 対応ログの - **R-001** を指摘として拾わない
out="$("$LF" "$FIXTURES/with-log.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 1 ]] || fail "should only parse one finding block"
assert_not_contains "$out" "対応" "must not treat log bullets as findings"

# 存在しないパス
if "$LF" /no/such/report.md 2>/dev/null; then
  fail "missing file should exit non-zero"
fi

# 無効な第2引数
set +e
"$LF" "$FIXTURES/open-one.md" --nope 2>"$tmpd/badmode"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "unknown mode should exit 1"
assert_contains "$(cat "$tmpd/badmode")" "unknown option" "bad option message"

# 引数なし: cwd に .pistack が無いときだけ exit 1（リポジトリ直下のレポートに依存しない）
mkdir -p "$tmpd/no-reports"
set +e
( cd "$tmpd/no-reports" && "$LF" 2>"$tmpd/usage" )
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "no-arg without .pistack should exit 1"
assert_contains "$(cat "$tmpd/usage")" "not found" "no-arg without .pistack says not found"

# ディレクトリ: 日付・NNN で最新
mkdir -p "$tmpd/reports"
cp "$FIXTURES/open-one.md" "$tmpd/reports/2026-01-01-a-001-REVIEW.md"
cp "$FIXTURES/indented-fixed.md" "$tmpd/reports/2026-01-01-a-002-REVIEW.md"
out="$("$LF" "$tmpd/reports" --all)"
assert_contains "$out" "fixed" "dir pick should use newest filename"

# 同一 mtime のタイブレーク: NNN のゼロ詰め辞書順で 010 が 002 より新しい
mkdir -p "$tmpd/sametime"
cat >"$tmpd/sametime/2026-01-01-a-002-REVIEW.md" <<'EOF'
### R-001 [high] seq 002

- 状態: open
EOF
cat >"$tmpd/sametime/2026-01-01-a-010-REVIEW.md" <<'EOF'
### R-001 [high] seq 010

- 状態: open
EOF
touch -t 202601010000 "$tmpd/sametime/2026-01-01-a-002-REVIEW.md" "$tmpd/sametime/2026-01-01-a-010-REVIEW.md"
out="$("$LF" "$tmpd/sametime" --all)"
assert_contains "$out" "seq 010" "same mtime tie-break picks the larger sequence"
assert_not_contains "$out" "seq 002" "same mtime tie-break ignores the smaller sequence"

# SPEC が同居しても *-REVIEW.md だけを選ぶ（SPEC の mtime が新しくても）
mkdir -p "$tmpd/spec-mixed"
cat >"$tmpd/spec-mixed/2026-01-01-mix-001-REVIEW.md" <<'EOF'
### R-001 [high] review wins over spec

- 状態: open
EOF
cat >"$tmpd/spec-mixed/2026-01-01-mix-002-SPEC.md" <<'EOF'
### R-001 [high] spec must not be listed

- 状態: open
EOF
touch -t 202601010000 "$tmpd/spec-mixed/2026-01-01-mix-001-REVIEW.md"
touch -t 202601020000 "$tmpd/spec-mixed/2026-01-01-mix-002-SPEC.md"
out="$("$LF" "$tmpd/spec-mixed" --all)"
assert_contains "$out" "review wins over spec" "REVIEW is selected next to a newer SPEC"
assert_not_contains "$out" "spec must not be listed" "*-SPEC.md is never scanned as a report"

# 新形式でない *-REVIEW.md は探索対象にしない（mtime が最新でも選ばない）
mkdir -p "$tmpd/noise"
cat >"$tmpd/noise/2026-01-01-real-001-REVIEW.md" <<'EOF'
### R-001 [high] real report

- 状態: open
EOF
cat >"$tmpd/noise/notes-REVIEW.md" <<'EOF'
### R-001 [high] noise report

- 状態: open
EOF
touch -t 202601010000 "$tmpd/noise/2026-01-01-real-001-REVIEW.md"
touch -t 202601020000 "$tmpd/noise/notes-REVIEW.md"
out="$("$LF" "$tmpd/noise" --all 2>"$tmpd/noise-err")"
assert_contains "$out" "real report" "valid report wins over a misnamed *-REVIEW.md"
assert_not_contains "$out" "noise report" "misnamed *-REVIEW.md is not scanned"
assert_contains "$(cat "$tmpd/noise-err")" "ignoring notes-REVIEW.md" "misnamed *-REVIEW.md warns"

# 旧形式 YYYY-MM-DD-REVIEW-<slug>-<NNN>.md は探索しない
mkdir -p "$tmpd/oldname"
cp "$FIXTURES/open-one.md" "$tmpd/oldname/2026-01-01-old-002-REVIEW.md"
cat >"$tmpd/oldname/2026-01-01-REVIEW-old-999.md" <<'EOF'
### R-001 [high] old format must be ignored

- 状態: open
EOF
touch -t 202601010000 "$tmpd/oldname/2026-01-01-old-002-REVIEW.md"
touch -t 202601020000 "$tmpd/oldname/2026-01-01-REVIEW-old-999.md"
out="$("$LF" "$tmpd/oldname" --all 2>"$tmpd/oldname-err")"
assert_contains "$out" "sample open" "new-format report is scanned"
assert_not_contains "$out" "old format must be ignored" "old-format filename is ignored"
assert_contains "$(cat "$tmpd/oldname-err")" "legacy report(s) ignored" "old-format filename shows a legacy hint"

# 旧形式しかないディレクトリは「レポートなし」
mkdir -p "$tmpd/oldname-only"
cp "$FIXTURES/open-one.md" "$tmpd/oldname-only/2026-01-01-REVIEW-old-only-001.md"
set +e
"$LF" "$tmpd/oldname-only" --all 2>"$tmpd/oldname-only-err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "old-format-only dir should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/oldname-only-err")" "no *-REVIEW.md" "old-format-only dir reports no reports"
assert_contains "$(cat "$tmpd/oldname-only-err")" "legacy report(s) ignored" "old-format-only dir shows a legacy hint"

# 旧形式でない *-REVIEW-* は legacy として数えない
mkdir -p "$tmpd/nonlegacy"
cp "$FIXTURES/open-one.md" "$tmpd/nonlegacy/2026-01-01-nonlegacy-001-REVIEW.md"
echo 'not a report' >"$tmpd/nonlegacy/notes-REVIEW-bar.md"
out="$("$LF" "$tmpd/nonlegacy" --all 2>"$tmpd/nonlegacy-err")"
assert_contains "$out" "sample open" "valid report is scanned"
assert_not_contains "$(cat "$tmpd/nonlegacy-err")" "legacy report(s) ignored" "non-legacy *-REVIEW-* must not be counted as legacy"

# 明示パスは名前検証しない（読み取り専用のため。削除する cleanup 側と非対称だが意図的）
out="$("$LF" "$tmpd/oldname/2026-01-01-REVIEW-old-999.md" --all 2>/dev/null)"
assert_contains "$out" "old format must be ignored" "explicit legacy path is read without name validation"
cat >"$tmpd/nonlegacy/notes-REVIEW-bar.md" <<'EOF'
### R-001 [high] explicit non-report path

- 状態: open
EOF
out="$("$LF" "$tmpd/nonlegacy/notes-REVIEW-bar.md" --all 2>/dev/null)"
assert_contains "$out" "explicit non-report path" "explicit non-report path is read without name validation"

# 指摘0件 → exit 3
set +e
"$LF" "$FIXTURES/nofindings.md" --all 2>"$tmpd/err"
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "no findings should exit 3 (got $ec)"
assert_contains "$(cat "$tmpd/err")" "no findings" "stderr message for empty report"

# new-review-file 直後のテンプレート → 0 指摘・exit 3
mkdir -p "$tmpd/gen"
tpl="$(cd "$tmpd/gen" && "$NF" "template-regression")"
[[ "$tpl" == "$tmpd/gen/.pistack/sessions/"*"template-regression-001-REVIEW.md" ]] ||
  fail "template should land in pistack (got $tpl)"
[[ ! -e "$tmpd/gen/tmp" ]] || fail "template writer must not create tmp/"
[[ ! -e "/tmp/pistack/${tpl##*/}" ]] || fail "template writer must not write /tmp/pistack"
set +e
out="$("$LF" "$tpl" --open 2>"$tmpd/tplerr")"
ec=$?
set -e
[[ "$ec" -eq 3 ]] || fail "fresh template should exit 3 (got $ec)"
[[ -z "$out" ]] || fail "fresh template --open should be empty"

mkdir -p "$tmpd/alias/.pistack/sessions" "$tmpd/alias-fb/pistack"
cp "$FIXTURES/open-one.md" "$tmpd/alias/.pistack/sessions/2026-01-01-z-001-REVIEW.md"
cat >"$tmpd/alias-fb/pistack/2026-01-01-foreign-001-REVIEW.md" <<'EOF'
### R-001 [high] foreign alias

- 状態: open
EOF
for alias in .pistack ".pistack/" ./.pistack; do
  out="$(cd "$tmpd/alias" && LIST_FINDINGS_TMP_DIR="$tmpd/alias-fb" "$LF" "$alias" --open 2>"$tmpd/alias-err")"
  assert_contains "$out" "sample open" "alias $alias selects pistack"
  assert_not_contains "$out" "foreign alias" "alias $alias does not read the fallback"
  assert_not_contains "$(cat "$tmpd/alias-err")" "using" "alias $alias does not announce a fallback"
done
out="$(cd "$tmpd/alias" && LIST_FINDINGS_TMP_DIR="$tmpd/alias-fb" "$LF" --open 2>"$tmpd/alias-none-err")"
assert_contains "$out" "sample open" "no argument selects pistack"
assert_not_contains "$out" "foreign alias" "no argument does not read the fallback"

mkdir -p "$tmpd/literal-tmp/tmp" "$tmpd/literal-tmp/.pistack/sessions"
cat >"$tmpd/literal-tmp/tmp/2026-01-01-lit-001-REVIEW.md" <<'EOF'
### R-001 [high] literal tmp report

- 状態: open
EOF
cp "$FIXTURES/open-one.md" "$tmpd/literal-tmp/.pistack/sessions/2026-01-01-home-001-REVIEW.md"
for alias in tmp tmp/ ./tmp; do
  out="$(cd "$tmpd/literal-tmp" && "$LF" "$alias" --open)"
  assert_contains "$out" "literal tmp report" "argument $alias reads the tmp directory"
  assert_not_contains "$out" "sample open" "argument $alias does not read pistack"
done

mkdir -p "$tmpd/outside/tmp" "$tmpd/outside/.pistack/sessions"
cat >"$tmpd/outside/tmp/2026-01-01-legacy-001-REVIEW.md" <<'EOF'
### R-001 [high] outside report

- 状態: open
EOF
cat >"$tmpd/outside/.pistack/sessions/2026-01-02-ns-001-REVIEW.md" <<'EOF'
### R-001 [high] namespace report

- 状態: open
EOF
touch -t 202601030000 "$tmpd/outside/tmp/2026-01-01-legacy-001-REVIEW.md"
touch -t 202601020000 "$tmpd/outside/.pistack/sessions/2026-01-02-ns-001-REVIEW.md"
out="$(cd "$tmpd/outside" && "$LF" --all)"
assert_contains "$out" "namespace report" "pistack is scanned"
assert_not_contains "$out" "outside report" "a report outside pistack is ignored even when newer"

mkdir -p "$tmpd/legacy-alias/.pistack/sessions" "$tmpd/legacy-alias-fb/pistack"
cat >"$tmpd/legacy-alias/.pistack/sessions/2026-01-01-REVIEW-a-001.md" <<'EOF'
### R-001 [high] legacy alias alpha

- 状態: open
EOF
cat >"$tmpd/legacy-alias/.pistack/sessions/2026-01-02-REVIEW-b-002.md" <<'EOF'
### R-001 [high] legacy alias beta

- 状態: open
EOF
cp "$FIXTURES/open-one.md" "$tmpd/legacy-alias-fb/pistack/2026-01-03-alias-fb-001-REVIEW.md"
set +e
out="$(cd "$tmpd/legacy-alias" && LIST_FINDINGS_TMP_DIR="$tmpd/legacy-alias-fb" "$LF" .pistack --all 2>"$tmpd/legacy-alias-err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "legacy-only pistack should stay and exit 1 (got $ec)"
assert_not_contains "$out" "legacy alias" "legacy reports are not listed"
assert_not_contains "$out" "sample open" "legacy-only pistack must not read the fallback"
[[ "$(grep -c 'legacy report(s) ignored' "$tmpd/legacy-alias-err")" -eq 1 ]] || fail "legacy hint must be printed exactly once"
assert_contains "$(cat "$tmpd/legacy-alias-err")" "2 legacy report(s) ignored in $tmpd/legacy-alias/.pistack/sessions" "legacy hint counts old-format names"
assert_contains "$(cat "$tmpd/legacy-alias-err")" "no *-REVIEW.md" "legacy-only pistack reports no reviews"

mkdir -p "$tmpd/nsonly/.pistack/sessions" "$tmpd/nofb/pistack"
cat >"$tmpd/nsonly/.pistack/sessions/2026-01-01-ns-only-001-REVIEW.md" <<'EOF'
### R-001 [high] namespace only

- 状態: open
EOF
cat >"$tmpd/nofb/pistack/2026-01-01-foreign-001-REVIEW.md" <<'EOF'
### R-001 [high] foreign only

- 状態: open
EOF
set +e
out="$(cd "$tmpd/nsonly" && LIST_FINDINGS_TMP_DIR="$tmpd/nofb" "$LF" --open 2>"$tmpd/nsonly-err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "pistack report should succeed (got $ec)"
assert_contains "$out" "namespace only" "pistack report is found"
assert_not_contains "$out" "foreign only" "fallback is not read"
assert_not_contains "$(cat "$tmpd/nsonly-err")" "using" "no fallback notice when pistack has reports"

mkdir -p "$tmpd/spec-only/.pistack/sessions" "$tmpd/spec-only-fb/pistack"
printf 'status: draft\n' >"$tmpd/spec-only/.pistack/sessions/2025-01-01-only-001-SPEC.md"
cat >"$tmpd/spec-only-fb/pistack/2025-01-01-foreign-001-REVIEW.md" <<'EOF'
### R-001 [critical] foreign

- 状態: open
EOF
set +e
out="$(cd "$tmpd/spec-only" && LIST_FINDINGS_TMP_DIR="$tmpd/spec-only-fb" "$LF" --all 2>"$tmpd/spec-only.err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "SPEC-only pistack must not fall back (got $ec)"
assert_not_contains "$out" "foreign" "foreign findings must not be listed"
assert_not_contains "$(cat "$tmpd/spec-only.err")" "using" "SPEC-only pistack must not announce a fallback"

mkdir -p "$tmpd/missing-home" "$tmpd/missing-fb/pistack"
cp "$FIXTURES/open-one.md" "$tmpd/missing-fb/pistack/1999-01-01-fallback-001-REVIEW.md"
set +e
err="$(cd "$tmpd/missing-home" && LIST_FINDINGS_TMP_DIR="$tmpd/missing-fb" "$LF" --open 2>&1 >/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing pistack should exit 1 (got $ec)"
assert_contains "$err" "not found: $tmpd/missing-home/.pistack/sessions" "missing pistack says not found"
[[ ! -e "$tmpd/missing-home/.pistack" ]] || fail "list-findings must not create pistack"
[[ -f "$tmpd/missing-fb/pistack/1999-01-01-fallback-001-REVIEW.md" ]] || fail "missing pistack must leave the fallback file"

# 別 slug: 新しい mtime の beta-001 が alpha-002 より優先
mkdir -p "$tmpd/cross"
cp "$FIXTURES/open-one.md" "$tmpd/cross/2026-01-01-alpha-002-REVIEW.md"
cat >"$tmpd/cross/2026-01-01-beta-001-REVIEW.md" <<'EOF'
### R-001 [high] beta wins

- 状態: open
EOF
touch -t 202601010000 "$tmpd/cross/2026-01-01-alpha-002-REVIEW.md"
touch -t 202601020000 "$tmpd/cross/2026-01-01-beta-001-REVIEW.md"
out="$("$LF" "$tmpd/cross" --all)"
assert_contains "$out" "beta wins" "newer mtime wins across sessions"

# --strict が欠落フィールドを警告
set +e
warn="$("$LF" "$FIXTURES/incomplete-block.md" --strict --all 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--strict with incomplete should exit 0"
assert_contains "$warn" "missing 場所" "--strict warns missing 場所"
assert_contains "$warn" "missing 問題" "--strict warns missing 問題"

# --strict 完全ブロック → 警告なし
set +e
out="$("$LF" "$FIXTURES/complete-block.md" --strict --all 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--strict complete should exit 0"
assert_not_contains "$out" "warning:" "no strict warnings for complete block"

# --strict 空値
set +e
warn="$("$LF" "$FIXTURES/empty-values.md" --strict --all 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--strict empty values should exit 0"
assert_contains "$warn" "empty 場所" "--strict warns empty 場所"
assert_contains "$warn" "empty 問題" "--strict warns empty 問題"

# --strict --open 併用
set +e
warn="$("$LF" "$FIXTURES/incomplete-block.md" --strict --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--strict --open should exit 0"
assert_contains "$warn" "missing" "--strict --open still warns"

# superseded は既定で除外（新しい superseded より古い open を選ぶ）
mkdir -p "$tmpd/sup"
cat >"$tmpd/sup/2026-01-01-active-001-REVIEW.md" <<'EOF'
---
status: open
---
### R-001 [high] active wins

- 場所: a:1
- 問題: x
- 状態: open
EOF
cat >"$tmpd/sup/2026-01-01-old-002-REVIEW.md" <<'EOF'
---
status: superseded
---
### R-001 [high] superseded loses

- 場所: b:1
- 問題: y
- 状態: fixed
EOF
touch -t 202601010000 "$tmpd/sup/2026-01-01-active-001-REVIEW.md"
touch -t 202601020000 "$tmpd/sup/2026-01-01-old-002-REVIEW.md"
out="$("$LF" "$tmpd/sup" --open)"
assert_contains "$out" "active wins" "superseded excluded despite newer mtime"
out="$("$LF" "$tmpd/sup" --include-closed --all)"
assert_contains "$out" "superseded loses" "--include-closed sees superseded"

# frontmatter なし + 本文の --- / status: superseded は誤読しない
mkdir -p "$tmpd/nofm"
printf '%s\n' '# no frontmatter' '' '---' 'status: superseded' '' '### R-001 [high] body ghost' '' '- 状態: open' >"$tmpd/nofm/2026-01-03-no-fm-001-REVIEW.md"
cp "$FIXTURES/open-one.md" "$tmpd/nofm/2026-01-01-has-fm-002-REVIEW.md"
touch -t 202601010000 "$tmpd/nofm/2026-01-01-has-fm-002-REVIEW.md"
touch -t 202601030000 "$tmpd/nofm/2026-01-03-no-fm-001-REVIEW.md"
out="$("$LF" "$tmpd/nofm" --open)"
assert_contains "$out" "body ghost" "no-fm must not be excluded as superseded"

# CRLF・大文字 status: superseded は除外
mkdir -p "$tmpd/fmcase"
printf '%s' $'---\r\nstatus: superseded\r\n---\r\n### R-001 [high] crlf loses\r\n\r\n- 状態: fixed\r\n' >"$tmpd/fmcase/2026-01-02-crlf-001-REVIEW.md"
cat >"$tmpd/fmcase/2026-01-01-capital-002-REVIEW.md" <<'EOF'
---
status: Superseded
---
### R-001 [high] capital loses

- 状態: fixed
EOF
cat >"$tmpd/fmcase/2026-01-01-active-003-REVIEW.md" <<'EOF'
---
status: open
---
### R-001 [high] active wins

- 場所: a:1
- 問題: x
- 状態: open
EOF
touch -t 202601010000 "$tmpd/fmcase/2026-01-01-capital-002-REVIEW.md"
touch -t 202601010000 "$tmpd/fmcase/2026-01-01-active-003-REVIEW.md"
touch -t 202601020000 "$tmpd/fmcase/2026-01-02-crlf-001-REVIEW.md"
out="$("$LF" "$tmpd/fmcase" --open)"
assert_contains "$out" "active wins" "CRLF/capital superseded excluded"

# status: "superseded"（引用符）
mkdir -p "$tmpd/quoted"
cat >"$tmpd/quoted/2026-01-01-q-001-REVIEW.md" <<'EOF'
---
status: "superseded"
---
### R-001 [high] quoted loses

- 状態: fixed
EOF
cat >"$tmpd/quoted/2026-01-01-q-active-002-REVIEW.md" <<'EOF'
---
status: open
---
### R-001 [high] quoted active

- 場所: a:1
- 問題: x
- 状態: open
EOF
touch -t 202601010000 "$tmpd/quoted/2026-01-01-q-001-REVIEW.md"
touch -t 202601020000 "$tmpd/quoted/2026-01-01-q-active-002-REVIEW.md"
out="$("$LF" "$tmpd/quoted" --open)"
assert_contains "$out" "quoted active" "quoted superseded excluded"

# status: 値の前後空白・タブ（表駆動）
trim_superseded=(
  'status: superseded'
  'status:  superseded'
  'status: superseded '
  $'status: superseded\t'
  $'status:\tsuperseded'
  'status: "superseded "'
)
i=0
for status_line in "${trim_superseded[@]}"; do
  i=$((i + 1))
  d="$tmpd/trim/$i"
  mkdir -p "$d"
  {
    echo '---'
    echo "$status_line"
    echo '---'
    echo '### R-001 [high] trim lose'
    echo ''
    echo '- 状態: fixed'
  } >"$d/2026-01-02-lose-001-REVIEW.md"
  cat >"$d/2026-01-01-active-002-REVIEW.md" <<'EOF'
---
status: open
---
### R-001 [high] trim active

- 場所: a:1
- 問題: x
- 状態: open
EOF
  touch -t 202601010000 "$d/2026-01-01-active-002-REVIEW.md"
  touch -t 202601020000 "$d/2026-01-02-lose-001-REVIEW.md"
  set +e
  combined="$( "$LF" "$d" --open 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -eq 0 ]] || fail "trim case $i should exit 0"
  assert_contains "$combined" "trim active" "trim case $i excludes padded superseded"
  assert_not_contains "$combined" "unknown report status" "trim case $i no false unknown"
done

mkdir -p "$tmpd/trim-open"
cat >"$tmpd/trim-open/2026-01-01-pad-001-REVIEW.md" <<'EOF'
---
status: open 
---
### R-001 [high] padded open

- 状態: open
EOF
set +e
warn="$( "$LF" "$tmpd/trim-open/2026-01-01-pad-001-REVIEW.md" --open 2>&1 >/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "padded open should exit 0"
assert_not_contains "$warn" "unknown report status" "status: open with trailing space is known"

mkdir -p "$tmpd/trim-bogus"
cat >"$tmpd/trim-bogus/2026-01-01-pad-001-REVIEW.md" <<'EOF'
---
status: bogus 
---
### R-001 [high] padded bogus

- 状態: open
EOF
set +e
warn="$( "$LF" "$tmpd/trim-bogus" --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "padded bogus should exit 0"
assert_contains "$warn" "unknown report status" "padded bogus still warns"
assert_not_contains "$warn" "bogus " "unknown warning uses trimmed status"

# 全件 superseded → exit 1
mkdir -p "$tmpd/allsup"
cat >"$tmpd/allsup/2026-01-01-s-001-REVIEW.md" <<'EOF'
---
status: superseded
---
### R-001 [high] only one

- 状態: fixed
EOF
set +e
"$LF" "$tmpd/allsup" --open 2>"$tmpd/allsup-err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "all superseded should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/allsup-err")" "all superseded" "stderr for all superseded"
set +e
out="$("$LF" "$tmpd/allsup" --include-closed --all 2>"$tmpd/allsup-inc")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--include-closed on all superseded should exit 0"
assert_contains "$out" "only one" "--include-closed picks superseded"

# --strict --open は fixed ブロックを警告しない
mkdir -p "$tmpd/strictfilt"
cat >"$tmpd/strictfilt/bad-fixed.md" <<'EOF'
### R-001 [high] still open

- 状態: open

### R-002 [low] fixed incomplete

- 状態: fixed
EOF
set +e
warn="$("$LF" "$tmpd/strictfilt/bad-fixed.md" --strict --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "--strict --open on mixed should exit 0"
assert_not_contains "$warn" "R-002" "strict --open should not warn on fixed blocks"

# 未知 status → 警告しつつ候補に残る
mkdir -p "$tmpd/bogus"
cat >"$tmpd/bogus/2026-01-01-bogus-001-REVIEW.md" <<'EOF'
---
status: bogus
---
### R-001 [high] bogus fm

- 場所: a:1
- 問題: x
- 状態: open
EOF
cat >"$tmpd/bogus/2026-01-01-good-002-REVIEW.md" <<'EOF'
---
status: open
---
### R-001 [high] good wins

- 場所: a:1
- 問題: x
- 状態: open
EOF
touch -t 202601010000 "$tmpd/bogus/2026-01-01-bogus-001-REVIEW.md"
touch -t 202601020000 "$tmpd/bogus/2026-01-01-good-002-REVIEW.md"
set +e
combined="$( "$LF" "$tmpd/bogus" --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "bogus status dir pick should exit 0"
assert_contains "$combined" "unknown report status" "warn on bogus status"
assert_contains "$combined" "good wins" "bogus does not exclude sibling"
[[ "$(echo "$combined" | grep -c 'unknown report status')" -eq 1 ]] || fail "unknown status warning once per file"

# frontmatter に status 行なし → 未知警告なし
mkdir -p "$tmpd/nostatus"
cat >"$tmpd/nostatus/2026-01-01-nost-001-REVIEW.md" <<'EOF'
---
title: only title
---
### R-001 [high] no status key

- 状態: open
EOF
set +e
warn="$( "$LF" "$tmpd/nostatus/2026-01-01-nost-001-REVIEW.md" --open 2>&1 >/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "no status key should exit 0"
assert_not_contains "$warn" "unknown report status" "no warn without status key"

# --include-closed で未知警告が増殖しない
set +e
warn2="$( "$LF" "$tmpd/bogus" --include-closed --all 2>&1 >/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "include-closed with bogus should exit 0"
[[ "$(echo "$warn2" | grep -c 'unknown report status')" -eq 1 ]] || fail "include-closed does not duplicate unknown warning"

# 指摘ブロックの 状態 値: 装飾・空白ゆれ
mkdir -p "$tmpd/fstate"
cat >"$tmpd/fstate/decor.md" <<'EOF'
### R-001 [high] star open

- 状態: **open**

### R-002 [low] backtick open

- 状態: `open`

### R-003 [low] plain fixed

- 状態: fixed

### R-004 [low] padded open

- 状態: open  

### R-005 [low] star fixed

- 状態: **fixed**
EOF
out="$("$LF" "$tmpd/fstate/decor.md" --open)"
[[ "$(echo "$out" | wc -l)" -eq 3 ]] || fail "--open should list three openish findings"
assert_contains "$out" "star open" "decorated **open**"
assert_contains "$out" "backtick open" "decorated backtick open"
assert_contains "$out" "padded open" "trailing space on open"
assert_not_contains "$out" "plain fixed" "decor.md --open omits fixed"

out_all="$("$LF" "$tmpd/fstate/decor.md" --all)"
assert_contains "$out_all" $'R-003\tlow\tfixed\t' "normalized fixed in --all"

# 未知の状態値 → 警告し --open に含める（安全側）
cat >"$tmpd/fstate/blocked.md" <<'EOF'
### R-001 [medium] blocked state

- 状態: blocked
EOF
set +e
combined="$( "$LF" "$tmpd/fstate/blocked.md" --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "blocked state should exit 0"
assert_contains "$combined" "unknown 状態" "warn on blocked"
assert_contains "$combined" "blocked state" "blocked listed in --open"

set +e
warn="$( "$LF" "$tmpd/fstate/blocked.md" --strict --all 2>&1 >/dev/null)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "strict --all on blocked should exit 0"
assert_contains "$warn" "unknown 状態" "strict warns blocked"

# _italic_ 状態値は open と同じ（警告なし）
mkdir -p "$tmpd/fstate"
cat >"$tmpd/fstate/italic.md" <<'EOF'
### R-001 [high] italic open

- 状態: _open_
EOF
set +e
combined="$( "$LF" "$tmpd/fstate/italic.md" --open 2>&1)"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "italic open should exit 0"
assert_contains "$combined" "italic open" "_open_ in --open"
assert_not_contains "$combined" "unknown 状態" "italic open no unknown warn"

# コードフェンス内の ### R-### は指摘に数えない（``` と ~~~）
mkdir -p "$tmpd/fence"
cat >"$tmpd/fence/in-fence.md" <<'EOF'
### R-001 [high] real finding

- 場所: a:1
- 問題: x
- 状態: open

## 例

```md
### R-002 [low] quoted example

- 状態: open
```

~~~
### R-003 [info] tilde quoted
~~~
EOF
out="$("$LF" "$tmpd/fence/in-fence.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 1 ]] || fail "only one finding outside fences"
assert_contains "$out" "real finding" "fence headings ignored"
assert_not_contains "$out" "quoted example" "backtick fence"
assert_not_contains "$out" "tilde quoted" "tilde fence"

# 未閉鎖フェンス以降も無視（制限として固定）
cat >"$tmpd/fence/unclosed.md" <<'EOF'
### R-001 [high] before fence

- 状態: open

```
### R-002 [low] after unclosed

- 状態: open
EOF
out="$("$LF" "$tmpd/fence/unclosed.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 1 ]] || fail "unclosed fence skips rest"
assert_contains "$out" "before fence" "finding before unclosed fence"

# フェンス内 HTML コメント + 引用見出し + フェンス外本物（R-001 回帰）
cat >"$tmpd/fence/comment-in-fence.md" <<'EOF'
### R-001 [high] real inside narrative

- 状態: open

```md
<!-- -->
### R-002 [low] quoted after comment in fence

- 状態: open
```

### R-003 [medium] real after fence

- 状態: open
EOF
out="$("$LF" "$tmpd/fence/comment-in-fence.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 2 ]] || fail "two real findings with fence+comment combo"
assert_contains "$out" "real inside narrative" "narrative finding kept"
assert_contains "$out" "real after fence" "finding after fence+comment"
assert_not_contains "$out" "quoted after comment" "quoted in fence ignored"

# フェンス内の未閉鎖コメント開始は region を壊さない
cat >"$tmpd/fence/open-comment-in-fence.md" <<'EOF'
### R-001 [high] real first

- 状態: open

```md
<!--
### R-002 [low] quoted under open comment

- 状態: open
```

### R-003 [medium] real after fence

- 状態: open
EOF
out="$("$LF" "$tmpd/fence/open-comment-in-fence.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 2 ]] || fail "open comment in fence must not swallow reals"
assert_contains "$out" "real first" "first real kept"
assert_contains "$out" "real after fence" "real after fence with open comment token"
assert_not_contains "$out" "quoted under open" "quoted under faux comment ignored"

# HTML コメント内のコードフェンス行はフェンス開始にしない
cat >"$tmpd/fence/fence-in-comment.md" <<'EOF'
<!--
```
### R-002 [low] inside comment fence line

- 状態: open
-->
### R-001 [high] real after comment

- 状態: open
EOF
out="$("$LF" "$tmpd/fence/fence-in-comment.md" --all)"
[[ "$(echo "$out" | wc -l)" -eq 1 ]] || fail "only real after HTML comment"
assert_contains "$out" "real after comment" "comment-wrapped fence line ignored"
assert_not_contains "$out" "inside comment fence" "heading in comment not parsed"

# CRLF の状態は fixed のまま
mkdir -p "$tmpd/crlf"
printf '%s\r\n' '### R-001 [high] crlf' '- 状態: fixed' >"$tmpd/crlf/2025-01-01-crlf-001-REVIEW.md"
set +e
out="$("$LF" "$tmpd/crlf/2025-01-01-crlf-001-REVIEW.md" --all 2>"$tmpd/crlf.err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "CRLF report should list findings (got $ec)"
[[ "$out" == $'R-001\thigh\tfixed\tcrlf' ]] || fail "CRLF state is fixed (got $(printf '%q' "$out"))"
assert_not_contains "$(cat "$tmpd/crlf.err")" "unknown" "CRLF fixed is a known state"

# --must-fix は open のうち low / info 以外。周回を続けるかの判定に使う。
cat >"$tmpd/gate.md" <<'EOF'
### R-001 [critical] data loss

- 状態: open

### R-002 [high] already fixed

- 状態: fixed

### R-003 [medium] wrong result

- 状態: open

### R-004 [low] rename

- 状態: open

### R-005 [info] note

- 状態: open

### R-006 [Low] case

- 状態: open

### R-007 [nit] unknown severity

- 状態: open
EOF
out="$("$LF" "$tmpd/gate.md" --must-fix)"
assert_contains "$out" $'R-001\tcritical\topen\t' "critical stays in --must-fix"
assert_contains "$out" $'R-003\tmedium\topen\t' "medium stays in --must-fix"
assert_contains "$out" $'R-007\tnit\topen\t' "unknown severity stays in --must-fix"
assert_not_contains "$out" "R-002" "fixed high is outside --must-fix"
assert_not_contains "$out" "R-004" "low is outside --must-fix"
assert_not_contains "$out" "R-005" "info is outside --must-fix"
assert_not_contains "$out" "R-006" "Low is outside --must-fix"
[[ "$(echo "$out" | wc -l)" -eq 3 ]] || fail "--must-fix should list three findings"

out="$("$LF" "$tmpd/gate.md" --open)"
assert_contains "$out" "R-004" "--open still lists low"
assert_contains "$out" "R-006" "--open still lists Low"

cat >"$tmpd/nits.md" <<'EOF'
### R-001 [low] optional

- 状態: open

### R-002 [info] fyi

- 状態: open
EOF
set +e
out="$("$LF" "$tmpd/nits.md" --must-fix 2>"$tmpd/nits.err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "low/info only --must-fix should exit 0 (got $ec)"
[[ -z "$out" ]] || fail "low/info only --must-fix should be empty"
out="$("$LF" "$tmpd/nits.md" --open)"
[[ "$(echo "$out" | wc -l)" -eq 2 ]] || fail "--open should still list both nits"

# --strict --must-fix は low の欠落を警告せず、must-fix の欠落は警告する
cat >"$tmpd/strict-gate.md" <<'EOF'
### R-001 [low] nit missing place

- 問題: cosmetic

- 状態: open

### R-002 [medium] real gap

- 問題: wrong

- 状態: open
EOF
warn="$("$LF" "$tmpd/strict-gate.md" --strict --must-fix 2>&1)"
assert_contains "$warn" "R-002" "strict --must-fix warns on medium"
assert_contains "$warn" "missing 場所" "strict --must-fix warns on a missing place"
assert_not_contains "$warn" "R-001" "strict --must-fix does not warn on low"

# regression: a stop marker outside the open counts (AC-009 / AC-010)
out="$("$LF" "$FIXTURES/regression-mixed.md" --regression)"
assert_contains "$out" $'R-002\tmedium\tregression\t' "--regression lists a medium regression"
assert_contains "$out" $'R-003\tlow\tregression\t' "--regression lists a low regression too"
assert_not_contains "$out" "R-001" "--regression omits open findings"
assert_not_contains "$out" "R-004" "--regression omits info open findings"

out="$("$LF" "$FIXTURES/regression-mixed.md" --open)"
assert_contains "$out" $'R-001\thigh\topen\t' "--open keeps open findings"
assert_contains "$out" $'R-004\tinfo\topen\t' "--open keeps info open findings"
assert_not_contains "$out" "regression" "--open never lists a regression"
assert_not_contains "$out" "R-002" "--open does not count a regression"

out="$("$LF" "$FIXTURES/regression-mixed.md" --must-fix)"
assert_contains "$out" $'R-001\thigh\topen\t' "--must-fix keeps the high open finding"
assert_not_contains "$out" "R-002" "--must-fix does not count a medium regression"
assert_not_contains "$out" "R-003" "--must-fix does not count a low regression"

out="$("$LF" "$FIXTURES/regression-only.md" --must-fix)"
[[ -z "$out" ]] || fail "--must-fix is empty when only regressions remain"
out="$("$LF" "$FIXTURES/regression-only.md" --regression)"
assert_contains "$out" $'R-001\thigh\tregression\t' "--regression lists the only finding"

out="$("$LF" "$FIXTURES/open-one.md" --regression)"
[[ -z "$out" ]] || fail "--regression is empty when no regression exists"

warn="$("$LF" "$FIXTURES/regression-mixed.md" --strict --regression 2>&1 >/dev/null || true)"
assert_not_contains "$warn" "unknown" "regression is a known state in --strict"
warn="$("$LF" "$FIXTURES/regression-mixed.md" --strict --all 2>&1 >/dev/null || true)"
assert_not_contains "$warn" "unknown" "--strict --all accepts the regression state"
warn="$("$LF" "$FIXTURES/regression-mixed.md" --strict --open 2>&1 >/dev/null || true)"
assert_not_contains "$warn" "unknown" "--strict --open does not warn about regression"

echo "test-list-findings: all passed"
