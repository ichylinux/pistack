#!/usr/bin/env bash
# list-findings.sh --summary が件数と規則の status をブロックから計算し、
# --sync-frontmatter がフロントマターをその値に直すこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-findings-summary: FAIL: $*" >&2
  exit 1
}

report() { # <file> <fm-severity> <fm-status> <blocks...> ; block = "<id> <sev> <state>"
  local f="$1" sev_line="$2" st_line="$3" b id sev st
  shift 3
  printf -- '---\ntitle: "t"\nseverity: %s\nstatus: %s\nsupersedes: []\n---\n\n## 指摘事項\n\n' "$sev_line" "$st_line" >"$f"
  for b in "$@"; do
    read -r id sev st <<<"$b"
    printf '### %s [%s] title\n- 場所: a.sh:1\n- 問題: x\n- 状態: %s\n\n' "$id" "$sev" "$st" >>"$f"
  done
  printf '```text\n### R-099 [critical] fenced example\n- 状態: open\n```\n\n## 対応ログ\n' >>"$f"
}
fm() { awk 'NR==1&&/^---/{f=1;next} f&&/^---/{exit} f' "$1"; }

# 見出しを medium に下げたのに、フロントマターは high: 3 のまま
report "$tmpd/a.md" '{ critical: 0, high: 3, medium: 0 }' open \
  "R-001 high open" "R-002 high open" "R-003 medium open"
out="$(bash "$LF" "$tmpd/a.md" --summary)"
[[ "$out" == $'critical=0\thigh=2\tmedium=1\topen=3\tquestion=0\tregression=0\tstatus=open' ]] ||
  fail "summary counts the headings ($out)"
grep -qF 'high: 3' "$tmpd/a.md" || fail "--summary must not write the file"
out2="$(bash "$LF" "$tmpd/a.md" --sync-frontmatter)"
[[ "$out2" == "$out" ]] || fail "--sync-frontmatter prints the same line"
grep -qxF 'severity: { critical: 0, high: 2, medium: 1 }' <<<"$(fm "$tmpd/a.md")" || fail "severity is synced ($(fm "$tmpd/a.md"))"
grep -qxF 'status: open' <<<"$(fm "$tmpd/a.md")" || fail "status stays open"
grep -qxF 'supersedes: []' <<<"$(fm "$tmpd/a.md")" || fail "other front matter is kept"

# regression を含むと partial（fixed と書かれていても）
report "$tmpd/r.md" '{ critical: 0, high: 1, medium: 1 }' fixed "R-001 high fixed" "R-002 medium regression"
out="$(bash "$LF" "$tmpd/r.md" --sync-frontmatter)"
[[ "$out" == *$'\tregression=1\tstatus=partial' ]] || fail "a regression makes partial ($out)"
grep -qxF 'status: partial' <<<"$(fm "$tmpd/r.md")" || fail "status is synced to partial"

# 全部閉じた → fixed、一部 → partial、question だけ残る → partial
report "$tmpd/f.md" '{ critical: 0, high: 0, medium: 0 }' open "R-001 high fixed" "R-002 medium wontfix"
[[ "$(bash "$LF" "$tmpd/f.md" --summary)" == *status=fixed ]] || fail "all closed is fixed"
report "$tmpd/p.md" '{ critical: 0, high: 0, medium: 0 }' open "R-001 high fixed" "R-002 medium open"
[[ "$(bash "$LF" "$tmpd/p.md" --summary)" == *status=partial ]] || fail "some closed is partial"
report "$tmpd/q.md" '{ critical: 0, high: 0, medium: 0 }' open "R-001 high question"
[[ "$(bash "$LF" "$tmpd/q.md" --summary)" == *$'\tquestion=1\tregression=0\tstatus=partial' ]] || fail "a question left is partial"

# 指摘0件 → ok
printf -- '---\nseverity: { critical: 0, high: 1, medium: 0 }\nstatus: open\n---\n\n## 指摘事項\n\nなし\n' >"$tmpd/n.md"
out="$(bash "$LF" "$tmpd/n.md" --sync-frontmatter)"
[[ "$out" == $'critical=0\thigh=0\tmedium=0\topen=0\tquestion=0\tregression=0\tstatus=ok' ]] || fail "no findings is ok ($out)"
grep -qxF 'status: ok' <<<"$(fm "$tmpd/n.md")" || fail "status synced to ok"

# superseded は変えない
report "$tmpd/s.md" '{ critical: 0, high: 0, medium: 0 }' superseded "R-001 high open"
bash "$LF" "$tmpd/s.md" --sync-frontmatter >/dev/null
grep -qxF 'status: superseded' <<<"$(fm "$tmpd/s.md")" || fail "superseded is kept"
grep -qxF 'severity: { critical: 0, high: 1, medium: 0 }' <<<"$(fm "$tmpd/s.md")" || fail "superseded still gets counts"

# 旧レポートの low / info は severity に足す
report "$tmpd/l.md" '{ critical: 0, high: 0, medium: 0 }' open "R-001 low open" "R-002 info fixed"
bash "$LF" "$tmpd/l.md" --sync-frontmatter >/dev/null
grep -qxF 'severity: { critical: 0, high: 0, medium: 0, low: 1, info: 1 }' <<<"$(fm "$tmpd/l.md")" || fail "low and info are kept"

# status 行が無い / ディレクトリ指定 → exit 1
printf -- '---\ntitle: x\n---\n\n### R-001 [high] t\n- 状態: open\n' >"$tmpd/nos.md"
set +e
bash "$LF" "$tmpd/nos.md" --sync-frontmatter >/dev/null 2>&1
ec1=$?
mkdir -p "$tmpd/dir"
cp "$tmpd/a.md" "$tmpd/dir/2026-12-01-x-001-REVIEW.md"
bash "$LF" "$tmpd/dir" --sync-frontmatter >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec1" -eq 1 ]] || fail "no status line exits 1 (got $ec1)"
[[ "$ec2" -eq 1 ]] || fail "a directory exits 1 (got $ec2)"

grep -qF -- '--sync-frontmatter' "$ROOT/skills/ichy-review/SKILL.md" || fail "ichy-review SKILL.md must use --sync-frontmatter"
grep -qF -- '--sync-frontmatter' "$ROOT/skills/ichy-fix/SKILL.md" || fail "ichy-fix SKILL.md must use --sync-frontmatter"

echo "test-findings-summary: OK"
