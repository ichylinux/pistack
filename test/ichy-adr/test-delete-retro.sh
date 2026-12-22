#!/usr/bin/env bash
# delete-retro.sh の契約テスト。ADR へ写し終えた RETRO だけを消し、失敗と対象外は残す。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DELETE="$ROOT/skills/ichy-adr/scripts/delete-retro.sh"
APPLY="$ROOT/skills/ichy-adr/scripts/apply-adr.sh"
SPLIT="$ROOT/skills/ichy-adr/scripts/split-genre.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-delete-retro: FAIL: $*" >&2
  exit 1
}

[[ -x "$DELETE" ]] || fail "delete-retro.sh is not executable"
if grep -q 'git' "$DELETE"; then
  fail "delete-retro.sh mentions git"
fi

real_before="$(git -C "$ROOT" status --short -- .pistack/adr .pistack/retrospecives)"

dec() {
  printf '### %s %s\n\n- 背景: b\n- 決定: %s\n- 理由: r\n- 影響: i\n' "$1" "$2" "$2"
}

write_retro() {
  local path="$1" slug="$2" body="$3"
  mkdir -p "$(dirname "$path")"
  if [[ -n "$slug" ]]; then
    cat >"$path" <<EOF
---
title: "t"
slug: "${slug}"
---

# RETRO

## 決定と理由

${body}
EOF
  else
    cat >"$path" <<EOF
# RETRO

## 決定と理由

${body}
EOF
  fi
}

apply_new() {
  bash "$APPLY" --docs "$1" --genre "$2" --new-genre --title "$2" \
    --adr "$3" --heading h \
    --background b --decision d --reason r --impact i \
    --source "$4" >/dev/null
}

apply_add() {
  bash "$APPLY" --docs "$1" --genre "$2" \
    --adr "$3" --heading h \
    --background b --decision d --reason r --impact i \
    --source "$4" >/dev/null
}

run_delete() {
  set +e
  out="$(bash "$DELETE" "$@" 2>"$tmp/last.err")"
  rc=$?
  set -e
}

# 引数不足は ADR も RETRO も触らない
run_delete
[[ "$rc" -eq 2 ]] || fail "missing --docs should exit 2, got $rc"

# --- 成功: 分割 part を含む source が揃ったファイルだけを消す ---
docs="$tmp/canon"
retro_dir="$tmp/retros"
mkdir -p "$retro_dir"
body="$(dec D-001 one; printf '\n'; dec D-002 two)"
ok_file="$retro_dir/2026-12-04-sample-RETRO.md"
other_file="$retro_dir/2026-12-04-other-RETRO.md"
write_retro "$ok_file" sample "$body"
write_retro "$other_file" other "$(dec D-001 side)"
apply_new "$docs" alpha ADR-001 'sample D-001'
apply_add "$docs" alpha ADR-002 'sample D-002'
apply_new "$docs" beta ADR-001 'other D-001'
printf '%s\n' 'left ADR-001' 'right ADR-002' >"$tmp/split.map"
bash "$SPLIT" --docs "$docs" --genre alpha --map "$tmp/split.map" >/dev/null
[[ -f "$docs/alpha/left.md" ]] || fail "split part missing"
grep -qF -- '- source: sample D-001' "$docs/alpha/left.md" || fail "source not in part"
grep -qF -- '- source: sample D-002' "$docs/alpha/right.md" || fail "second source not in part"
[[ -f "$docs/README.md" ]] || fail "index missing before delete"

run_delete --docs "$docs" "$ok_file"
[[ "$rc" -eq 0 ]] || fail "successful path should exit 0, got $rc"
printf '%s\n' "$out" | grep -qF "deleted: $ok_file" || fail "deleted line missing: [$out]"
[[ ! -e "$ok_file" ]] || fail "successful RETRO was not deleted"
[[ -d "$retro_dir" ]] || fail "retrospecives directory was removed"
[[ -f "$other_file" ]] || fail "RETRO outside the input was deleted"
[[ -d "$docs" && -f "$docs/README.md" && -f "$docs/alpha/left.md" ]] || fail "canonical was removed"
[[ -f "$docs/beta.md" ]] || fail "sibling genre was removed"

# --- 失敗と対象外は残る ---
partial="$retro_dir/2026-12-04-partial-RETRO.md"
write_retro "$partial" partial "$(dec D-001 one; printf '\n'; dec D-002 two)"
apply_new "$docs" gamma ADR-001 'partial D-001'
set +e
bash "$APPLY" --docs "$docs" --genre delta --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i \
  --source 'partial D-002' >/dev/null 2>"$tmp/apply.err"
apply_rc=$?
set -e
[[ "$apply_rc" -eq 1 ]] || fail "second apply should fail without --new-genre"
grep -q 'refusing new genre:' "$tmp/apply.err" || fail "apply failure message"
run_delete --docs "$docs" "$partial"
[[ "$rc" -eq 1 ]] || fail "incomplete source should exit 1, got $rc"
[[ -f "$partial" ]] || fail "apply failure deleted the RETRO"
printf '%s\n' "$out" | grep -qF "kept: $partial" || fail "kept line missing: [$out]"
grep -q 'source missing: partial D-002' "$tmp/last.err" || fail "missing source message"

dup="$retro_dir/2026-12-04-dup-RETRO.md"
write_retro "$dup" dup "$(dec D-001 one; printf '\n'; dec D-001 two)"
apply_new "$docs" epsilon ADR-001 'dup D-001'
run_delete --docs "$docs" "$dup"
[[ "$rc" -eq 1 ]] || fail "duplicate id should exit 1"
[[ -f "$dup" ]] || fail "duplicate id deleted the RETRO"
grep -q 'duplicate decision:' "$tmp/last.err" || fail "duplicate message"

nosection="$retro_dir/2026-12-04-nosection-RETRO.md"
mkdir -p "$(dirname "$nosection")"
printf '# RETRO\n\n## 学び\n\n- 背景: x\n' >"$nosection"
run_delete --docs "$docs" "$nosection"
[[ "$rc" -eq 1 ]] || fail "missing section should exit 1"
[[ -f "$nosection" ]] || fail "parse failure deleted the RETRO"
grep -q 'no decision section' "$tmp/last.err" || fail "missing section message"

empty="$retro_dir/2026-12-04-empty-RETRO.md"
printf '# RETRO\n\n## 決定と理由\n\n<!-- none -->\n' >"$empty"
run_delete --docs "$docs" "$empty"
[[ "$rc" -eq 1 ]] || fail "zero decisions should exit 1"
[[ -f "$empty" ]] || fail "zero decisions deleted the RETRO"
grep -q 'no decisions:' "$tmp/last.err" || fail "no decisions message"

noslug="$retro_dir/2026-12-04-noslug-RETRO.md"
write_retro "$noslug" "" "$(dec D-001 one)"
apply_new "$docs" zeta ADR-001 'noslug D-001'
run_delete --docs "$docs" "$noslug"
[[ "$rc" -eq 1 ]] || fail "missing slug should exit 1"
[[ -f "$noslug" ]] || fail "missing slug deleted the RETRO"
grep -q 'no slug:' "$tmp/last.err" || fail "no slug message"

wrong="$retro_dir/2026-12-04-wrong-RETRO.md"
write_retro "$wrong" wrong "$(dec D-001 one)"
apply_new "$docs" eta ADR-001 'someone D-001'
run_delete --docs "$docs" "$wrong"
[[ "$rc" -eq 1 ]] || fail "wrong slug source should exit 1"
[[ -f "$wrong" ]] || fail "wrong source deleted the RETRO"

# 1行に複数の source が並ぶ節も、ペアごとに出典として数える
multi_a="$retro_dir/2026-12-04-multia-RETRO.md"
multi_b="$retro_dir/2026-12-04-multib-RETRO.md"
multi_docs="$tmp/multi-docs"
write_retro "$multi_a" multia "$(dec D-001 one; printf '\n'; dec D-002 two)"
write_retro "$multi_b" multib "$(dec D-001 one)"
apply_new "$multi_docs" iota ADR-001 'multia D-001 multib D-001 multia D-002'
run_delete --docs "$multi_docs" "$multi_a"
[[ "$rc" -eq 0 ]] || fail "multi-source line should delete multia, got $rc: $(cat "$tmp/last.err")"
[[ ! -e "$multi_a" ]] || fail "multi-source RETRO was not deleted"
run_delete --docs "$multi_docs" "$multi_b"
[[ "$rc" -eq 0 ]] || fail "multi-source line should delete multib, got $rc"
[[ ! -e "$multi_b" ]] || fail "second multi-source RETRO was not deleted"

# 複数並びでも、slug の一部や別 slug のペアは出典にしない
multi_c="$retro_dir/2026-12-04-multic-RETRO.md"
write_retro "$multi_c" multic "$(dec D-001 one; printf '\n'; dec D-002 two)"
apply_new "$multi_docs" kappa ADR-001 'xmultic D-001 multic D-002'
run_delete --docs "$multi_docs" "$multi_c"
[[ "$rc" -eq 1 ]] || fail "partial slug match should keep the RETRO"
[[ -f "$multi_c" ]] || fail "partial slug match deleted the RETRO"
grep -q 'source missing: multic D-001' "$tmp/last.err" || fail "multi missing message"

index_only="$retro_dir/2026-12-04-index-RETRO.md"
index_docs="$tmp/index-docs"
write_retro "$index_only" indexed "$(dec D-001 one)"
apply_new "$index_docs" theta ADR-001 'indexed D-009'
printf '\n- source: indexed D-001\n' >>"$index_docs/README.md"
run_delete --docs "$index_docs" "$index_only"
[[ "$rc" -eq 1 ]] || fail "index-only source should exit 1"
[[ -f "$index_only" ]] || fail "index source deleted the RETRO"

link="$tmp/link-only/2026-12-05-link-RETRO.md"
mkdir -p "$(dirname "$link")"
ln -s "$other_file" "$link"
run_delete --docs "$docs" "$link"
[[ "$rc" -eq 1 ]] || fail "symlink RETRO should exit 1"
[[ -L "$link" ]] || fail "symlink RETRO was removed"
[[ -f "$other_file" ]] || fail "symlink target was removed"
grep -q 'refusing symlink:' "$tmp/last.err" || fail "symlink message"

# パスが無い実行は、成功した列挙ファイルだけを消す
plain="$retro_dir/notes-RETRO.md"
write_retro "$plain" plain "$(dec D-001 one)"
apply_new "$docs" iota ADR-001 'plain D-001'
outside="$tmp/outside/2026-12-04-out-RETRO.md"
write_retro "$outside" out "$(dec D-001 one)"
apply_new "$docs" kappa ADR-001 'out D-001'
run_delete --docs "$docs" --dir "$retro_dir"
[[ "$rc" -eq 1 ]] || fail "mixed no-path run should exit 1, got $rc"
[[ ! -e "$other_file" ]] || fail "covered listed RETRO was kept"
printf '%s\n' "$out" | grep -qF "deleted: $other_file" || fail "batch deleted line missing: [$out]"
[[ -f "$partial" && -f "$dup" && -f "$empty" && -f "$nosection" ]] || fail "failed RETRO was deleted in batch"
[[ -f "$noslug" && -f "$wrong" && -f "$index_only" ]] || fail "uncovered RETRO was deleted in batch"
[[ -f "$plain" ]] || fail "non-matching name was deleted by listing"
[[ -f "$outside" ]] || fail "RETRO in another directory was deleted"
[[ -d "$retro_dir" ]] || fail "directory removed by a partial batch"

# 列挙が symlink で失敗したときは、source が揃っていても何も消さない
listed="$tmp/listed"
mkdir -p "$listed"
covered="$listed/2026-12-04-covered-RETRO.md"
write_retro "$covered" covered "$(dec D-001 one)"
apply_new "$docs" lambda ADR-001 'covered D-001'
ln -s "$covered" "$listed/2026-12-05-alias-RETRO.md"
run_delete --docs "$docs" --dir "$listed"
[[ "$rc" -eq 1 ]] || fail "symlink listing should exit 1, got $rc"
[[ -f "$covered" ]] || fail "listing failure deleted a covered RETRO"
[[ -L "$listed/2026-12-05-alias-RETRO.md" ]] || fail "listing symlink was removed"
grep -q 'refusing symlink:' "$tmp/last.err" || fail "listing symlink message"
[[ -z "$out" ]] || fail "listing failure should print nothing, got [$out]"

# 列挙がすべて成功したときは exit 0。ディレクトリは残る
clean="$tmp/clean"
mkdir -p "$clean"
c1="$clean/2026-12-04-c1-RETRO.md"
c2="$clean/2026-12-04-c2-RETRO.md"
write_retro "$c1" c1 "$(dec D-001 one)"
write_retro "$c2" c2 "$(dec D-001 one)"
apply_new "$docs" mu ADR-001 'c1 D-001'
apply_new "$docs" nu ADR-001 'c2 D-001'
run_delete --docs "$docs" --dir "$clean"
[[ "$rc" -eq 0 ]] || fail "all-success no-path should exit 0, got $rc"
[[ ! -e "$c1" && ! -e "$c2" ]] || fail "successful listed files were kept"
[[ -d "$clean" ]] || fail "empty retrospecives directory was removed"

# 0 retros は何も消さず、ディレクトリも作らない
none="$tmp/none"
mkdir -p "$none"
run_delete --docs "$docs" --dir "$none"
[[ "$rc" -eq 0 ]] || fail "empty dir should exit 0, got $rc"
[[ -z "$out" ]] || fail "empty dir should print nothing, got [$out]"
[[ -d "$none" ]] || fail "empty dir was removed"
missing="$tmp/missing-retros"
run_delete --docs "$docs" --dir "$missing"
[[ "$rc" -eq 0 ]] || fail "missing dir should exit 0, got $rc"
[[ ! -e "$missing" ]] || fail "missing dir was created"

# ADR ディレクトリが無い、symlink、曖昧なジャンルパスでは消さない
stay="$tmp/stay/2026-12-04-stay-RETRO.md"
write_retro "$stay" stay "$(dec D-001 one)"
apply_new "$docs" xi ADR-001 'stay D-001'
absent="$tmp/no-canon"
run_delete --docs "$absent" "$stay"
[[ "$rc" -eq 1 ]] || fail "missing canonical should exit 1"
[[ -f "$stay" ]] || fail "missing canonical deleted the RETRO"
[[ ! -e "$absent" ]] || fail "missing canonical was created"

docs_link="$tmp/canon-link"
ln -s "$docs" "$docs_link"
run_delete --docs "$docs_link" "$stay"
[[ "$rc" -eq 1 ]] || fail "symlink canonical should exit 1"
[[ -f "$stay" ]] || fail "symlink canonical deleted the RETRO"
grep -q 'refusing symlink:' "$tmp/last.err" || fail "canonical symlink message"

amb="$tmp/ambig"
mkdir -p "$amb/both"
printf 'x\n' >"$amb/both.md"
run_delete --docs "$amb" "$stay"
[[ "$rc" -eq 1 ]] || fail "ambiguous genre should exit 1"
[[ -f "$stay" ]] || fail "ambiguous genre deleted the RETRO"
grep -q 'ambiguous genre path:' "$tmp/last.err" || fail "ambiguous message"

# 追跡ファイルの削除は rm であり、ステージされない
repo="$tmp/repo"
mkdir -p "$repo/retros" "$repo/canon"
git -C "$repo" init -q
git -C "$repo" config user.email test@example.com
git -C "$repo" config user.name test
tracked="$repo/retros/2026-12-04-tracked-RETRO.md"
write_retro "$tracked" tracked "$(dec D-001 one)"
apply_new "$repo/canon" omicron ADR-001 'tracked D-001'
git -C "$repo" add -- "retros/2026-12-04-tracked-RETRO.md"
git -C "$repo" commit -q -m 'add retro'
run_delete --docs "$repo/canon" "$tracked"
[[ "$rc" -eq 0 ]] || fail "tracked success should exit 0, got $rc"
[[ ! -e "$tracked" ]] || fail "tracked RETRO was not deleted"
[[ -d "$repo/retros" ]] || fail "tracked parent directory was removed"
short="$(git -C "$repo" status --short -- "retros/2026-12-04-tracked-RETRO.md")"
[[ "$short" == " D retros/2026-12-04-tracked-RETRO.md" ]] || fail "expected unstaged delete, got [$short]"
staged="$(git -C "$repo" diff --cached --name-only)"
[[ -z "$staged" ]] || fail "deletion was staged: [$staged]"

# 明示パスはファイル名パターンを要求しない。引数なしでは残る
odd_dir="$tmp/odd"
odd="$odd_dir/notes-RETRO.md"
write_retro "$odd" odd "$(dec D-001 one)"
apply_new "$docs" pi ADR-001 'odd D-001'
run_delete --docs "$docs" --dir "$odd_dir"
[[ "$rc" -eq 0 ]] || fail "pattern-free dir should exit 0, got $rc"
[[ -f "$odd" ]] || fail "non-matching name was deleted without a path"
run_delete --docs "$docs" "$odd"
[[ "$rc" -eq 0 ]] || fail "explicit non-matching path should exit 0, got $rc"
[[ ! -e "$odd" ]] || fail "explicit path did not delete a covered file"
[[ -d "$odd_dir" ]] || fail "parent of an explicit path was removed"

# --- 評価済み: 不明確と判定した決定は --skipped で渡し、そのファイルを消す ---
sk_docs="$tmp/skipped-docs"
sk_partial="$retro_dir/2026-12-04-skpartial-RETRO.md"
write_retro "$sk_partial" skpartial "$(dec D-001 one; printf '\n'; dec D-002 two)"
apply_new "$sk_docs" alpha ADR-001 'skpartial D-001'
run_delete --docs "$sk_docs" --skipped "D-002" "$sk_partial"
[[ "$rc" -eq 0 ]] || fail "skipped unclear id should delete, got $rc: $(cat "$tmp/last.err")"
printf '%s\n' "$out" | grep -qF "deleted: $sk_partial" || fail "skipped delete line missing: [$out]"
[[ ! -e "$sk_partial" ]] || fail "evaluated RETRO with a skipped id was kept"
grep -qF -- '- source: skpartial D-001' "$sk_docs/alpha.md" || fail "clear decision was not written"

# 全決定が不明確なら、ADR に1つも書かずにその RETRO を消す
sk_all="$retro_dir/2026-12-04-skall-RETRO.md"
write_retro "$sk_all" skall "$(dec D-001 one; printf '\n'; dec D-002 two)"
run_delete --docs "$sk_docs" --skipped "D-001 D-002" "$sk_all"
[[ "$rc" -eq 0 ]] || fail "all-skipped RETRO should delete, got $rc: $(cat "$tmp/last.err")"
[[ ! -e "$sk_all" ]] || fail "fully skipped RETRO was kept"

# ADR ディレクトリが無くても、全決定が --skipped なら評価済みとして消す
sk_nodocs="$retro_dir/2026-12-04-sknodocs-RETRO.md"
write_retro "$sk_nodocs" sknodocs "$(dec D-001 one)"
run_delete --docs "$tmp/no-such-canon" --skipped "D-001" "$sk_nodocs"
[[ "$rc" -eq 0 ]] || fail "all-skipped RETRO without canonical should delete, got $rc: $(cat "$tmp/last.err")"
[[ ! -e "$sk_nodocs" ]] || fail "all-skipped RETRO without canonical was kept"

# RETRO に無い id を --skipped で渡すと消さない
sk_unknown="$retro_dir/2026-12-04-skunknown-RETRO.md"
write_retro "$sk_unknown" skunknown "$(dec D-001 one)"
run_delete --docs "$sk_docs" --skipped "D-001 D-009" "$sk_unknown"
[[ "$rc" -eq 1 ]] || fail "unknown skipped id should exit 1, got $rc"
[[ -f "$sk_unknown" ]] || fail "unknown skipped id deleted the RETRO"
grep -q 'unknown skipped id: D-009' "$tmp/last.err" || fail "unknown skipped message"

# source にも --skipped にも無い決定が残るファイルは消さない
sk_plain="$retro_dir/2026-12-04-skplain-RETRO.md"
write_retro "$sk_plain" skplain "$(dec D-001 one; printf '\n'; dec D-002 two)"
apply_new "$sk_docs" beta ADR-001 'skplain D-001'
run_delete --docs "$sk_docs" --skipped "D-001" "$sk_plain"
[[ "$rc" -eq 1 ]] || fail "id neither sourced nor skipped should keep, got $rc"
[[ -f "$sk_plain" ]] || fail "unsourced id deleted the RETRO"
grep -q 'source missing: skplain D-002' "$tmp/last.err" || fail "unsourced message"

# --skipped はパス指定が要る。引数なしの一括削除では使わない
run_delete --docs "$sk_docs" --skipped "D-001"
[[ "$rc" -eq 2 ]] || fail "--skipped without a path should exit 2, got $rc"
run_delete --docs "$sk_docs" --skipped "R-001" "$sk_plain"
[[ "$rc" -eq 2 ]] || fail "bad skipped id should exit 2, got $rc"
grep -q 'bad skipped id: R-001' "$tmp/last.err" || fail "bad skipped id message"

# --skipped でも、parse 失敗と slug 無しは消さない
sk_noslug="$retro_dir/2026-12-04-sknoslug-RETRO.md"
write_retro "$sk_noslug" "" "(none)"
run_delete --docs "$sk_docs" --skipped "D-001" "$sk_noslug"
[[ "$rc" -eq 1 ]] || fail "skipped run without slug should exit 1, got $rc"
[[ -f "$sk_noslug" ]] || fail "skipped run deleted a RETRO without slug"

real_after="$(git -C "$ROOT" status --short -- .pistack/adr .pistack/retrospecives)"
[[ "$real_before" == "$real_after" ]] || fail "real canonical or RETRO changed"

echo "test-delete-retro: OK"
