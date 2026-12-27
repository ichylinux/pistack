#!/usr/bin/env bash
# review-state.sh が question・regression・must-fix・解決済みを1行で判定すること、
# list-findings.sh --question が question の行を出すこと、ichy-mode が出口を state=resolved で決めること。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RS="$ROOT/skills/ichy-cleanup/scripts/review-state.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-review-state: FAIL: $*" >&2
  exit 1
}

report() { # <file> <blocks...> ; block = "<id> <sev> <state>"
  local f="$1" b id sev st
  shift
  printf -- '---\ntitle: "t"\nstatus: open\n---\n\n## 指摘事項\n\n' >"$f"
  for b in "$@"; do
    read -r id sev st <<<"$b"
    printf '### %s [%s] title %s\n- 場所: a.sh:1\n- 問題: x\n- 状態: %s\n\n' "$id" "$sev" "$id" "$st" >>"$f"
  done
  printf '## 対応ログ\n' >>"$f"
}

report "$tmpd/q.md" "R-001 high fixed" "R-002 medium question"
out="$(bash "$RS" "$tmpd/q.md")"
[[ "$out" == $'state=question\tmust_fix=0\tquestion=1\tregression=0' ]] || fail "one question ($out)"
# must-fix と regression が空でも question は出口にしない
[[ -z "$(bash "$LF" "$tmpd/q.md" --must-fix)" ]] || fail "--must-fix must not list a question"
[[ -z "$(bash "$LF" "$tmpd/q.md" --regression)" ]] || fail "--regression must not list a question"
out="$(bash "$LF" "$tmpd/q.md" --question)"
[[ "$out" == $'R-002\tmedium\tquestion\ttitle R-002' ]] || fail "--question lists the question row ($out)"

report "$tmpd/r.md" "R-001 high open" "R-002 medium regression" "R-003 low question"
out="$(bash "$RS" "$tmpd/r.md")"
[[ "$out" == $'state=regression\tmust_fix=1\tquestion=1\tregression=1' ]] || fail "regression wins ($out)"

report "$tmpd/m.md" "R-001 high open" "R-002 low open"
out="$(bash "$RS" "$tmpd/m.md")"
[[ "$out" == $'state=must-fix\tmust_fix=1\tquestion=0\tregression=0' ]] || fail "must-fix ($out)"

report "$tmpd/ok.md" "R-001 high fixed" "R-002 low open" "R-003 medium wontfix"
out="$(bash "$RS" "$tmpd/ok.md")"
[[ "$out" == $'state=resolved\tmust_fix=0\tquestion=0\tregression=0' ]] || fail "resolved ($out)"

printf -- '---\nstatus: ok\n---\n\n## 指摘事項\n\nなし\n' >"$tmpd/none.md"
out="$(bash "$RS" "$tmpd/none.md")"
[[ "$out" == $'state=resolved\tmust_fix=0\tquestion=0\tregression=0' ]] || fail "no findings is resolved ($out)"

# 書き終えていない REVIEW は、指摘の有無にかかわらず、出口にも、解決済みにもしない
NR="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
FINISH="$ROOT/skills/ichy-review/scripts/finish-review.sh"
PICK="$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh"
CLEAN="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
TARGETS="$ROOT/skills/ichy-retrospective/scripts/list-retro-targets.sh"
LN="$ROOT/skills/ichy-mode/scripts/loop-next.sh"
expect_unfinished() { # <project dir> <stub> <message> [<counts>] [<open n/total>]
  local got req counts="${4:-must_fix=0 question=0 regression=0}"
  got="$(bash "$RS" "$2")"
  [[ "$got" == "state=unfinished"$'\t'"${counts// /$'\t'}" ]] || fail "$3: state ($got)"
  got="$(cd "$1" && bash "$PICK")"
  [[ "$got" == $'resume\treview-open\tfoo\t'"$2" ]] || fail "$3: resume ($got)"
  for req in implement review-fix session-complete resume; do
    got="$(bash "$LN" --request "$req" --start "$2" --latest "$2")"
    [[ "$got" == next=stop-unfinished$'\t'* ]] || fail "$3: loop-next $req ($got)"
  done
  got="$(cd "$1" && bash "$CLEAN")"
  [[ "$got" != *"DELETE ["* && "$got" == *"unresolved (status="*", open ${5:-0/0})"* ]] || fail "$3: cleanup ($got)"
  got="$(cd "$1" && bash "$TARGETS")"
  [[ -z "$got" ]] || fail "$3: retro targets ($got)"
}
p="$(cd "$tmpd" && pwd -P)/first"
mkdir -p "$p/.pistack/sessions"
printf -- '---\ntitle: "foo"\nstatus: implemented\n---\n' >"$p/.pistack/sessions/2026-12-01-foo-001-SPEC.md"
stub="$(cd "$p" && bash "$NR" foo)"
expect_unfinished "$p" "$stub" "implemented SPEC and a template"
# 対象と範囲を先に埋めても、要約が案内文のままなら書きかけである
sed -i.bak -e 's/^target: TBD$/target: a.sh/' -e 's/^scope: TBD$/scope: all/' "$stub" && rm -f "$stub.bak"
expect_unfinished "$p" "$stub" "target and scope filled, summary not"
# written 行の無い古い REVIEW は、従来どおり、指摘0件で記入欄が残るときだけ書きかけである
cp "$stub" "$tmpd/keep.md"
sed -i.bak '/^written:/d' "$stub" && rm -f "$stub.bak"
expect_unfinished "$p" "$stub" "no written line, template left"
sed -i.bak 's/^（3行以内。.*$/判定: OK/' "$stub" && rm -f "$stub.bak"
[[ "$(bash "$RS" "$stub")" == state=resolved$'\t'* ]] || fail "a written report without findings is resolved even when open"
cp "$tmpd/keep.md" "$stub"
# 指摘なしで書き終えると ok になり、解決済みになる
bash "$FINISH" "$stub" >/dev/null
[[ "$(bash "$RS" "$stub")" == state=resolved$'\t'* ]] || fail "a finished report without findings is resolved"
[[ "$(cd "$p" && bash "$PICK")" == "no open session" ]] || fail "a finished report closes the session"
[[ "$(bash "$LN" --request implement --start "$stub" --latest "$stub")" == next=retro$'\t'* ]] || fail "a finished report goes to retro"

p="$(cd "$tmpd" && pwd -P)/again"
mkdir -p "$p/.pistack/sessions"
report "$p/.pistack/sessions/2026-12-01-foo-001-REVIEW.md" "R-001 high open"
stub="$(cd "$p" && bash "$NR" foo --supersede-previous 2>/dev/null)"
expect_unfinished "$p" "$stub" "superseded REVIEW and a template"

# より新しい REVIEW が書き終わっていれば、残った雛形はセッションを開いたままにしない
newer="$(cd "$p" && bash "$NR" foo)"
bash "$FINISH" "$newer" >/dev/null
[[ "$(cd "$p" && bash "$PICK")" == "no open session" ]] || fail "a template with a newer finished REVIEW is closed"

# 指摘を書いた途中で中断した REVIEW
p="$(cd "$tmpd" && pwd -P)/partial"
mkdir -p "$p/.pistack/sessions" "$p/.pistack/retrospecives"
stub="$(cd "$p" && bash "$NR" foo)"
today="$(date +%Y-%m-%d)"
printf -- '---\nslug: "foo"\nsession_date: %s\n---\n' "$today" >"$p/.pistack/retrospecives/$today-foo-RETRO.md"
cp "$stub" "$tmpd/blank.md"
with_findings() { # <blocks...> ; block = "<sev> <state>"。雛形の「なし」を指摘に置き換える
  local b n=0 sev st
  : >"$tmpd/blocks"
  for b in "$@"; do
    n=$((n + 1))
    read -r sev st <<<"$b"
    printf '### R-%03d [%s] t\n- 場所: a.sh:1\n- 問題: x\n- 状態: %s\n\n' "$n" "$sev" "$st" >>"$tmpd/blocks"
  done
  awk -v blocks="$tmpd/blocks" '
    /^なし$/ { while ((getline line < blocks) > 0) print line; next }
    { print }
  ' "$tmpd/blank.md" >"$stub"
}
check_partial() { # <message> <counts> <open n/total> <state after finish> <blocks...>
  local msg="$1" counts="$2" openn="$3" after="$4" got
  shift 4
  with_findings "$@"
  expect_unfinished "$p" "$stub" "$msg" "$counts" "$openn"
  # 要約と範囲を書いても、fix が使う --sync-frontmatter を実行しても、書きかけのままである
  sed -i.bak -e 's/^target: TBD$/target: a.sh/' -e 's/^scope: TBD$/scope: all/' -e 's/^（3行以内。.*$/判定: 要修正/' "$stub"
  rm -f "$stub.bak"
  bash "$LF" "$stub" --sync-frontmatter >/dev/null
  expect_unfinished "$p" "$stub" "$msg, synced" "$counts" "$openn"
  (cd "$p" && bash "$CLEAN" --apply >/dev/null)
  [[ -f "$stub" ]] || fail "$msg: cleanup --apply must keep it"
  # written 行が無ければ、書き終えた REVIEW と同じ従来の判定になる
  sed '/^written:/d' "$stub" >"$tmpd/nomark.md"
  got="$(bash "$RS" "$tmpd/nomark.md")"
  [[ "$got" == "state=$after"$'\t'"${counts// /$'\t'}" ]] || fail "$msg: no written line ($got)"
  bash "$FINISH" "$stub" >/dev/null
  got="$(bash "$RS" "$stub")"
  [[ "$got" == "state=$after"$'\t'"${counts// /$'\t'}" ]] || fail "$msg: finished ($got)"
}
check_partial "must-fix" "must_fix=1 question=0 regression=0" 1/1 must-fix "high open"
[[ "$(bash "$LN" --request resume --start "$stub" --latest "$stub")" == next=fix$'\t'* ]] || fail "a finished report goes to fix"
check_partial "question" "must_fix=1 question=1 regression=0" 1/2 question "high open" "medium question"
check_partial "regression" "must_fix=0 question=0 regression=1" 0/1 regression "high regression"
check_partial "closed findings" "must_fix=0 question=0 regression=0" 0/1 resolved "high fixed"
# 書き終えると、残っている RETRO に従って掃除できる
got="$(cd "$p" && bash "$CLEAN")"
[[ "$got" == *"DELETE ["* ]] || fail "a finished resolved report can be deleted ($got)"

# コードフェンスの途中で切れた書きかけも、閉じ忘れではなく書きかけとして再開する
with_findings "high open"
printf '```bash\n' >>"$stub"
[[ "$(bash "$RS" "$stub")" == state=unfinished$'\t'* ]] || fail "an unfinished report with an open fence"
bash "$FINISH" "$stub" >/dev/null
[[ "$(bash "$RS" "$stub")" == state=unclosed$'\t'* ]] || fail "a finished report with an open fence"

# 新しい REVIEW が置き換えたら、書きかけに数えない
with_findings "high open"
newer="$(cd "$p" && bash "$NR" foo --supersede-previous 2>/dev/null)"
[[ "$(bash "$RS" "$stub")" == state=must-fix$'\t'* ]] || fail "a superseded report is not unfinished"
bash "$FINISH" "$newer" >/dev/null
[[ "$(cd "$p" && bash "$PICK")" == "no open session" ]] || fail "a superseded unfinished report does not keep the session open"

report "$tmpd/u.md" "R-001 high fixed"
printf '<!-- open comment\n' >>"$tmpd/u.md"
out="$(bash "$RS" "$tmpd/u.md")"
[[ "$out" == state=unclosed$'\t'* ]] || fail "unclosed comment ($out)"

set +e
bash "$RS" "$tmpd/missing.md" >/dev/null 2>&1
ec=$?
bash "$RS" >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing report exits 1 (got $ec)"
[[ "$ec2" -eq 2 ]] || fail "no argument exits 2 (got $ec2)"

grep -qF 'review-state.sh' "$MODE" || fail "ichy-mode SKILL.md must name review-state.sh"
grep -qF '`state=resolved`' "$MODE" || fail "ichy-mode SKILL.md must exit the loop on state=resolved"

echo "test-review-state: OK"
