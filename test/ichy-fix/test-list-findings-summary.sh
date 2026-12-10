#!/usr/bin/env bash
# list-findings.sh の --question / --summary / --sync-frontmatter。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-list-findings-summary: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

# report <path> <fm severity line> <fm status> <block>...  block = "R-001|high|open"
report() {
  local path="$1" sev_line="$2" st="$3" b id sev state
  shift 3
  {
    printf -- '---\ntitle: "t"\n%s\nstatus: %s\nsupersedes: []\n---\n\n## 指摘事項\n\n' "$sev_line" "$st"
    printf '<!--\n### R-099 [critical] 雛形\n- 状態: open\n-->\n\n'
    for b in "$@"; do
      IFS='|' read -r id sev state <<<"$b"
      printf '### %s [%s] title %s\n- 場所: a:1\n- 問題: p\n- 状態: %s\n\n' "$id" "$sev" "$id" "$state"
    done
    printf '## 対応ログ\n'
  } >"$path"
}

f="$tmpd/a.md"
report "$f" 'severity: { critical: 0, high: 3, medium: 0 }' open \
  'R-001|high|open' 'R-002|high|fixed' 'R-003|medium|question' 'R-004|medium|open'

# --question は状態 question の行だけ
assert_eq "$(bash "$LF" "$f" --question)" $'R-003\tmedium\tquestion\ttitle R-003' "--question rows"

# --summary は見出しから数える（フロントマターは見ない）
assert_eq "$(bash "$LF" "$f" --summary)" \
  $'critical=0\thigh=2\tmedium=2\tlow=0\tinfo=0\topen=2\tmust_fix=2\tquestion=1\tregression=0\tstatus=partial' \
  "--summary counts"

# 見出しと食い違うフロントマターを --sync-frontmatter が直す
bash "$LF" "$f" --sync-frontmatter >/dev/null
grep -qx 'severity: { critical: 0, high: 2, medium: 2 }' "$f" || fail "severity not synced: $(grep '^severity' "$f")"
grep -qx 'status: partial' "$f" || fail "status not synced"
grep -q '^### R-001 \[high\]' "$f" || fail "sync changed the body"

# regression があれば partial（open が0でも fixed にしない）
g="$tmpd/g.md"
report "$g" 'severity: { critical: 0, high: 0, medium: 0 }' fixed 'R-001|high|fixed' 'R-002|medium|regression'
assert_eq "$(bash "$LF" "$g" --summary | tr '\t' '\n' | grep '^status=')" "status=partial" "regression -> partial"
bash "$LF" "$g" --sync-frontmatter >/dev/null
grep -qx 'status: partial' "$g" || fail "regression report should be synced to partial"

# 全部閉じたら fixed、全部 open なら open、指摘なしは ok
h="$tmpd/h.md"
report "$h" 'severity: { critical: 0, high: 0, medium: 0 }' open 'R-001|critical|fixed' 'R-002|medium|wontfix'
assert_eq "$(bash "$LF" "$h" --summary | tr '\t' '\n' | grep '^status=')" "status=fixed" "all closed -> fixed"
report "$h" 'severity: { critical: 0, high: 0, medium: 0 }' open 'R-001|critical|open'
assert_eq "$(bash "$LF" "$h" --summary | tr '\t' '\n' | grep '^status=')" "status=open" "nothing moved -> open"
printf -- '---\nseverity: { critical: 1, high: 0, medium: 0 }\nstatus: open\n---\n\n## 指摘事項\n\nなし\n' >"$h"
assert_eq "$(bash "$LF" "$h" --summary | tr '\t' '\n' | grep '^status=')" "status=ok" "no findings -> ok"
bash "$LF" "$h" --sync-frontmatter >/dev/null
grep -qx 'status: ok' "$h" || fail "no findings should sync to ok"
grep -qx 'severity: { critical: 0, high: 0, medium: 0 }' "$h" || fail "no findings severity"

# superseded は変えない
report "$h" 'severity: { critical: 0, high: 0, medium: 0 }' superseded 'R-001|high|open'
bash "$LF" "$h" --sync-frontmatter >/dev/null
grep -qx 'status: superseded' "$h" || fail "superseded must stay"
grep -qx 'severity: { critical: 0, high: 1, medium: 0 }' "$h" || fail "superseded severity still synced"

# フロントマターに status が無ければ書き換えずに失敗する
printf -- '---\ntitle: x\n---\n\n### R-001 [high] t\n- 状態: open\n' >"$h"
cp "$h" "$tmpd/before.md"
set +e
bash "$LF" "$h" --sync-frontmatter >/dev/null 2>&1
rc=$?
set -e
assert_eq "$rc" 1 "missing front matter lines"
cmp -s "$h" "$tmpd/before.md" || fail "failed sync changed the file"

echo "test-list-findings-summary: OK"
