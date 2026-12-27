#!/usr/bin/env bash
# finish-review.sh が件数と status を書いてから written を yes にすること、失敗したら印を付けないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
FINISH="$ROOT/skills/ichy-review/scripts/finish-review.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-finish-review: FAIL: $*" >&2
  exit 1
}
code() {
  set +e
  bash "$FINISH" "$@" >/dev/null 2>&1
  local ec=$?
  set -e
  printf '%s\n' "$ec"
}

r="$(cd "$tmpd" && bash "$NF" "Finish")"
[[ "$(grep -c '^written: no$' "$r")" == 1 ]] || fail "the template starts with written: no"
printf '\n### R-001 [high] t\n- 状態: open\n\nwritten: no\n' >>"$r"
bash "$LF" "$r" --sync-frontmatter >/dev/null
grep -qx 'written: no' <(sed -n '1,/^supersedes:/p' "$r") || fail "--sync-frontmatter must not change written"
sed 's/^status: open$/status: ok/' "$r" >"$tmpd/edited.md"
cp "$tmpd/edited.md" "$r"
out="$(bash "$FINISH" "$r")"
[[ "$out" == "$(bash "$LF" "$r" --summary)" ]] || fail "prints the summary line ($out)"
grep -qx 'severity: { critical: 0, high: 1, medium: 0 }' "$r" || fail "severity is written"
grep -qx 'status: open' "$r" || fail "status is written"
[[ "$(grep -c '^written: yes$' "$r")" == 1 && "$(tail -1 "$r")" == "written: no" ]] || fail "only the front matter line changes"
cp "$r" "$tmpd/once.md"
bash "$FINISH" "$r" >/dev/null
cmp -s "$r" "$tmpd/once.md" || fail "a second run changes nothing"

# written 行の無い古い REVIEW には足す
printf -- '---\nstatus: open\n---\n\nなし\n' >"$tmpd/old.md"
bash "$FINISH" "$tmpd/old.md" >/dev/null
[[ "$(sed -n '1,/^written: yes$/p' "$tmpd/old.md" | grep -c '^---$')" == 1 ]] || fail "written is added inside the front matter"
grep -qx 'status: ok' "$tmpd/old.md" || fail "no findings is ok"

[[ "$(code)" == 2 ]] || fail "no argument exits 2"
[[ "$(code "$r" "$r")" == 2 ]] || fail "two arguments exit 2"
[[ "$(code "$tmpd/missing.md")" == 1 ]] || fail "a missing report exits 1"
printf -- '---\nwritten: no\n---\n' >"$tmpd/nostatus.md"
[[ "$(code "$tmpd/nostatus.md")" == 1 ]] || fail "no status line exits 1"
printf -- '---\nstatus: open\nwritten: no\n' >"$tmpd/noclose.md"
[[ "$(code "$tmpd/noclose.md")" == 1 ]] || fail "an open front matter exits 1"
printf -- '---\nstatus: open\nwritten: no\n---\n' >"$tmpd/real.md"
ln -s "$tmpd/real.md" "$tmpd/link.md"
[[ "$(code "$tmpd/link.md")" == 1 ]] || fail "a symlink exits 1"
for f in nostatus noclose real; do
  grep -qx 'written: no' "$tmpd/$f.md" || fail "$f must stay unfinished"
done
[[ -z "$(find "$tmpd" -name '*.ichy-tmp.*')" ]] || fail "no temporary file is left"

echo "test-finish-review: OK"
