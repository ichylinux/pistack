#!/usr/bin/env bash
# fix-record.sh が fix のモデルと、回帰の再 fix の使用済みを REVIEW に残すこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FR="$ROOT/skills/ichy-mode/scripts/fix-record.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
NEW="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-fix-record: FAIL: $*" >&2
  exit 1
}

S="$tmpd/.pistack/sessions"
mkdir -p "$S"

report() { # <name> <state>
  printf -- '---\ntitle: "foo"\nslug: "foo"\nstatus: partial\nsupersedes: []\n---\n\n## 指摘事項\n\n### R-001 [high] t\n- 場所: a.sh:1\n- 問題: x\n- 状態: %s\n\n## 対応ログ\n\nregression_refix: body\n' "$2" >"$S/$1"
}
code() { # <args...>
  local ec=0
  bash "$FR" "$@" >/dev/null 2>&1 || ec=$?
  printf '%s' "$ec"
}

r1="$S/2026-12-01-foo-001-REVIEW.md"
r2="$S/2026-12-01-foo-002-REVIEW.md"
report "${r1##*/}" open
report "${r2##*/}" regression

# 記録が無い。本文の同じ文字列は記録ではない
[[ "$(bash "$FR" show --latest "$r2")" == $'refix=available\trefix_report=-\tfix_model=-' ]] || fail "no record"
[[ -z "$(bash "$FR" list --latest "$r2")" ]] || fail "body text is not a record"

# fix のモデルは次の REVIEW から読める。書き直せる。フロントマターの他の行と本文は変わらない
cp "$r1" "$tmpd/before"
bash "$FR" fix --report "$r1" --model p/weak
bash "$FR" fix --report "$r1" --model 'p/mid@300k'
[[ "$(bash "$FR" show --latest "$r2")" == *$'\tfix_model=p/mid@300k' ]] || fail "last fix model"
grep -vx 'fix_model: "p/mid@300k"' "$r1" | cmp -s - "$tmpd/before" || fail "only the key is added"

# 再 fix は regression があるときに1回だけ
[[ "$(code refix --report "$r1" --model p/strong)" == 1 ]] || fail "refix needs a regression"
[[ "$(code refix --report "$r2" --model p/strong --replace)" == 1 ]] || fail "--replace needs a record"
bash "$FR" refix --report "$r2" --model p/strong
[[ "$(code refix --report "$r2" --model p/strong)" == 1 ]] || fail "refix is allowed once"
bash "$FR" refix --report "$r2" --model p/strong2 --replace
[[ "$(bash "$FR" list --latest "$r2")" == "$r2" ]] || fail "list prints the marked REVIEW"

# frontmatter の同期と再レビューのあとも記録が残り、別の REVIEW の回帰では使えない
sed -i 's/^- 状態: regression/- 状態: fixed/' "$r2"
[[ "$(bash "$LF" "$r2" --sync-frontmatter)" == *$'\tstatus=fixed' ]] || fail "a fixed regression closes the report"
r3="$(cd "$tmpd" && bash "$NEW" foo --supersede-previous 2>/dev/null | tail -1)"
[[ "$r3" == *-foo-003-REVIEW.md ]] || fail "re-review path ($r3)"
report "${r3##*/}" regression
[[ "$(bash "$FR" show --latest "$r3")" == "refix=used"$'\t'"refix_report=$r2"$'\t'"fix_model=p/strong2" ]] ||
  fail "used after a re-review ($(bash "$FR" show --latest "$r3"))"
[[ "$(code refix --report "$r3" --model p/strong)" == 1 ]] || fail "without --start every REVIEW counts"
[[ "$(code refix --report "$r3" --model p/strong --start "$r2")" == 1 ]] || fail "refix is once per loop"

# 再 fix のあとの通常の fix が、直前の fix になる。モデルが不明でも記録は残る
[[ "$(bash "$FR" list --latest "$r3" --refix-only)" == "$r2" ]] || fail "only the re-fix ran"
bash "$FR" fix --report "$r2" --model p/later
[[ "$(bash "$FR" show --latest "$r3")" == *$'\tfix_model=p/later' ]] || fail "the later fix is the last one"
bash "$FR" fix --report "$r2" --model -
[[ "$(bash "$FR" show --latest "$r3")" == *$'\tfix_model=-' ]] || fail "an unknown model"
[[ -z "$(bash "$FR" list --latest "$r3" --refix-only)" ]] || fail "a normal fix ran after the re-fix"
[[ "$(bash "$FR" list --latest "$r3")" == "$r2" ]] || fail "the re-fix stays used"

# --start より前の記録は別のループのもの。refix は前にあった fix_model を消す
[[ "$(bash "$FR" show --latest "$r3" --start "$r3")" == refix=available* ]] || fail "a new loop"
bash "$FR" fix --report "$r3" --model p/once
bash "$FR" refix --report "$r3" --model p/strong --start "$r3"
[[ "$(bash "$FR" list --latest "$r3" --start "$r3" --refix-only)" == "$r3" ]] || fail "refix drops an earlier fix_model"
[[ "$(code refix --report "$r2" --model p/x --start "$r3")" == 2 ]] || fail "--start is newer than --report"
u="$S/2026-12-01-baz-001-REVIEW.md"
printf -- '---\ntitle: "baz"\nslug: "baz"\nstatus: partial\nsupersedes: []\n---\n\n## 指摘事項\n\n### R-001 [high] t\n- 場所: a.sh:1\n- 問題: x\n- 状態: regression\n\n## 対応ログ\n' >"$u"
bash "$FR" refix --report "$u" --model -
[[ "$(sed -n 's/^regression_refix: "\(.*\)"$/\1/p' "$u")" == - ]] ||
  fail "refix records an unknown model as -"
[[ "$(code refix --report "$u" --model -)" == 1 ]] || fail "refix is allowed once even with an unknown model"

# 別 slug は別のセッション
report 2026-12-01-foo-bar-001-REVIEW.md regression
[[ "$(bash "$FR" show --latest "$S/2026-12-01-foo-bar-001-REVIEW.md")" == refix=available* ]] || fail "another slug"

# 引数の誤りは 2、無いファイル・シンボリックリンク・フロントマター無しは 1 で、何も変えない
[[ "$(code fix --report "$r1" --model 'a b')" == 2 ]] || fail "a model with a space"
[[ "$(code fix --report "$r1" --model 'a"b')" == 2 ]] || fail "a model with a quote"
[[ "$(code fix --report "$r1")" == 2 ]] || fail "a missing model"
[[ "$(code show --report "$r1")" == 2 ]] || fail "show takes --latest"
[[ "$(code nope)" == 2 ]] || fail "an unknown command"
[[ "$(code show --latest "$S/2026-12-01-foo-009-REVIEW.md")" == 1 ]] || fail "a missing file"
ln -s "$r1" "$S/2026-12-01-ln-001-REVIEW.md"
[[ "$(code fix --report "$S/2026-12-01-ln-001-REVIEW.md" --model p/x)" == 1 ]] || fail "a symlink"
printf 'no front matter\n' >"$S/2026-12-01-nofm-001-REVIEW.md"
[[ "$(code fix --report "$S/2026-12-01-nofm-001-REVIEW.md" --model p/x)" == 1 ]] || fail "no front matter"
[[ "$(cat "$S/2026-12-01-nofm-001-REVIEW.md")" == "no front matter" ]] || fail "a refused write changes nothing"

echo "test-fix-record: OK"
