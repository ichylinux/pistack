#!/usr/bin/env bash
# request-menu.sh build の番号と resolve の対応を、ASK 0/1/2件 × 振り返り 0/1件 × 4状態で固定する。
# resolve は build --save が保存した一覧だけを読み、入力が変わっても提示した番号で解決する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RM="$ROOT/skills/ichy-mode/scripts/request-menu.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-request-menu: FAIL: $*" >&2
  exit 1
}

S="/w/.pistack/sessions"
printf 'resume\treview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\n' "$S" >"$tmpd/pick-resume"
printf 'choose\nreview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\tdirty\nspec-pending\tbar\t%s/2026-12-02-bar-001-SPEC.md\tclean\n' "$S" "$S" >"$tmpd/pick-choose"
printf 'busy\nbusy\treview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\th:o\n' "$S" >"$tmpd/pick-busy"
printf 'no open session\n' >"$tmpd/pick-none"
: >"$tmpd/asks-0"
printf '2026-12-09\t依頼なし一覧\t%s/2026-12-09-依頼なし一覧-001-ASK.md\n' "$S" >"$tmpd/asks-1"
printf '2026-12-09\tA\t%s/2026-12-09-a-003-ASK.md\n2026-12-08\tB\t%s/2026-12-08-b-001-ASK.md\n' "$S" "$S" >"$tmpd/asks-2"
: >"$tmpd/retro-0"
printf 'TARGET\tdone\t%s/2026-11-01-done-001-SPEC.md\nASK\tdone\t%s/2026-11-01-done-002-ASK.md\n' "$S" "$S" >"$tmpd/retro-1"

menu() { # <cmd> <state> <k> <r> [args...]
  local cmd="$1" st="$2" k="$3" r="$4"
  shift 4
  if [[ "$cmd" == "resolve" ]]; then
    bash "$RM" build --pick-out "$tmpd/pick-$st" --asks-out "$tmpd/asks-$k" --retro-out "$tmpd/retro-$r" \
      --save "$tmpd/saved" >/dev/null
    bash "$RM" resolve "$@" --from "$tmpd/saved"
    return
  fi
  bash "$RM" "$cmd" --pick-out "$tmpd/pick-$st" --asks-out "$tmpd/asks-$k" --retro-out "$tmpd/retro-$r" "$@"
}
kinds() { menu build "$@" | sed '1d' | cut -f1,2 | tr '\t\n' ':,'; }

for k in 0 1 2; do
  ask=""
  for ((i = 1; i <= k; i++)); do ask="${ask}$i:ask,"; done
  for r in 0 1; do
    # resume
    want="$ask"
    n=$k
    want="${want}$((n + 1)):resume,$((n + 2)):implement,$((n + 3)):spec-only,"
    [[ "$r" -eq 0 ]] || want="${want}$((n + 4)):retro,"
    got="$(kinds resume "$k" "$r")"
    [[ "$got" == "$want" ]] || fail "resume k=$k r=$r: $got (want $want)"
    [[ "$(menu build resume "$k" "$r" | head -1)" == "state=resume" ]] || fail "resume state line"
    # choose
    want="${ask}$((n + 1)):session,$((n + 2)):session,"
    [[ "$r" -eq 0 ]] || want="${want}$((n + 3)):retro,"
    got="$(kinds choose "$k" "$r")"
    [[ "$got" == "$want" ]] || fail "choose k=$k r=$r: $got (want $want)"
    # busy
    want="${ask}$((n + 1)):other-request,$((n + 2)):wait,"
    [[ "$r" -eq 0 ]] || want="${want}$((n + 3)):retro,"
    got="$(kinds busy "$k" "$r")"
    [[ "$got" == "$want" ]] || fail "busy k=$k r=$r: $got (want $want)"
    # no open session
    want="$ask"
    [[ "$r" -eq 0 ]] || want="${want}$((n + 1)):retro,"
    if [[ -z "$want" ]]; then
      out="$(menu build none "$k" "$r")"
      [[ "$out" == $'state=no open session\nprompt=free-text' ]] || fail "empty no-open-session menu ($out)"
    else
      got="$(kinds none "$k" "$r")"
      [[ "$got" == "$want" ]] || fail "none k=$k r=$r: $got (want $want)"
    fi
  done
done

# resume・k=1・振り返りありで 4 は spec-only（振り返りではない）、5 が振り返り
out="$(menu resolve resume 1 1 --answer 4)"
[[ "$out" == $'kind=spec-only\tslug=\tpath=' ]] || fail "4 is spec-only ($out)"
out="$(menu resolve resume 1 1 --answer 5)"
[[ "$out" == $'kind=retro\tslug=\tpath=' ]] || fail "5 is retro ($out)"
out="$(menu resolve resume 1 1 --answer 2)"
[[ "$out" == $'kind=resume\tslug=foo\tpath='"$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "2 is resume ($out)"
out="$(menu resolve resume 1 1 --answer 1)"
[[ "$out" == $'kind=ask\tslug=依頼なし一覧\tpath='"$S/2026-12-09-依頼なし一覧-001-ASK.md" ]] || fail "1 is the ASK row ($out)"
# 行の表示名
line="$(menu build resume 1 1 | sed -n 2p)"
[[ "$line" == $'1\task\tタスクメモ「依頼なし一覧」（2026-12-09）\t'* ]] || fail "ASK label ($line)"

# choose: 番号、slug、パス、振り返り、一致しない自由記述
out="$(menu resolve choose 2 1 --answer 4)"
[[ "$out" == $'kind=session\tslug=bar\tpath='"$S/2026-12-02-bar-001-SPEC.md" ]] || fail "choose number ($out)"
out="$(menu resolve choose 2 1 --answer foo)"
[[ "$out" == $'kind=session\tslug=foo\tpath='"$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "choose by slug ($out)"
out="$(menu resolve choose 2 1 --answer "$S/2026-12-02-bar-001-SPEC.md")"
[[ "$out" == $'kind=session\tslug=bar\tpath='* ]] || fail "choose by path ($out)"
out="$(menu resolve choose 0 0 --answer 振り返り)"
[[ "$out" == $'kind=retro\tslug=\tpath=' ]] || fail "振り返り by text wins ($out)"
set +e
out="$(menu resolve choose 2 1 --answer a)"
ec=$?
set -e
[[ "$ec" -eq 1 && "$out" == reprompt ]] || fail "an ASK slug is not chosen by text in choose ($out)"
set +e
out="$(menu resolve resume 0 0 --answer 9)"
ec=$?
set -e
[[ "$ec" -eq 1 && "$out" == reprompt ]] || fail "a number without a row reprompts ($ec $out)"
# choose 以外の自由記述は依頼
out="$(menu resolve none 0 0 --answer "ログイン画面を直して")"
[[ "$out" == $'kind=free-text\tslug=\tpath=' ]] || fail "free text is the request ($out)"
out="$(menu resolve busy 0 1 --answer 2)"
[[ "$out" == $'kind=wait\tslug=\tpath=' ]] || fail "busy 2 is wait ($out)"

# build --save は stdout と同じ一覧を保存する
out="$(bash "$RM" build --pick-out "$tmpd/pick-resume" --asks-out "$tmpd/asks-1" --retro-out "$tmpd/retro-1" --save "$tmpd/shown")"
[[ "$out" == "$(cat "$tmpd/shown")" ]] || fail "build --save writes the shown list"
# 提示したあとで ASK が閉じても（k=1 → k=0）、resolve は提示した一覧で解決する
: >"$tmpd/asks-1"
out="$(bash "$RM" resolve --answer 4 --from "$tmpd/shown")"
[[ "$out" == $'kind=spec-only\tslug=\tpath=' ]] || fail "4 stays spec-only after the inputs change ($out)"
out="$(bash "$RM" resolve --answer 1 --from "$tmpd/shown")"
[[ "$out" == $'kind=ask\tslug=依頼なし一覧\tpath='"$S/2026-12-09-依頼なし一覧-001-ASK.md" ]] || fail "1 stays the shown ASK row ($out)"
printf '2026-12-09\t依頼なし一覧\t%s/2026-12-09-依頼なし一覧-001-ASK.md\n' "$S" >"$tmpd/asks-1"
# 行の無い一覧を保存したときは、番号は出し直し、自由記述は依頼
bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" --save "$tmpd/empty" >/dev/null
set +e
out="$(bash "$RM" resolve --answer 1 --from "$tmpd/empty")"
ec=$?
set -e
[[ "$ec" -eq 1 && "$out" == reprompt ]] || fail "a number on an empty saved list reprompts ($ec $out)"
out="$(bash "$RM" resolve --answer "x を直して" --from "$tmpd/empty")"
[[ "$out" == $'kind=free-text\tslug=\tpath=' ]] || fail "free text on an empty saved list ($out)"
# 保存ファイルが無い、--from が無い、入力オプションを resolve に渡す: usage エラー
set +e
bash "$RM" resolve --answer 1 --from "$tmpd/no-such-file" >/dev/null 2>&1
ec1=$?
bash "$RM" resolve --answer 1 >/dev/null 2>&1
ec2=$?
bash "$RM" resolve --answer 1 --from "$tmpd/shown" --asks-out "$tmpd/asks-0" >/dev/null 2>&1
ec3=$?
printf 'not a list\n' >"$tmpd/bad"
bash "$RM" resolve --answer 1 --from "$tmpd/bad" >/dev/null 2>&1
ec4=$?
set -e
[[ "$ec1" -eq 2 ]] || fail "a missing saved list exits 2 ($ec1)"
[[ "$ec2" -eq 2 ]] || fail "resolve without --from exits 2 ($ec2)"
[[ "$ec3" -eq 2 ]] || fail "resolve does not take input options ($ec3)"
[[ "$ec4" -eq 3 ]] || fail "a file that is not a saved list exits 3 ($ec4)"

# 実スクリプトでの統合: 未完了なし・ASK 1件
w="$tmpd/real"
mkdir -p "$w/.pistack/sessions"
(cd "$w" && git init -q)
cat >"$w/.pistack/sessions/2026-12-09-memo-001-ASK.md" <<'ASK'
---
title: "Memo"
slug: "memo"
number: 001
date: 2026-12-09
status: in-progress
---
ASK
out="$(cd "$w" && bash "$RM" build --save "$tmpd/real-shown")"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$w/.pistack/sessions/2026-12-09-memo-001-ASK.md" ]] ||
  fail "integration build ($out)"
# 一覧を出したあとで ASK が done になっても、1 は提示した ASK の行のまま
sed -i.bak 's/^status: in-progress$/status: done/' "$w/.pistack/sessions/2026-12-09-memo-001-ASK.md"
rm -f "$w/.pistack/sessions/2026-12-09-memo-001-ASK.md.bak"
out="$(cd "$w" && bash "$RM" resolve --answer 1 --from "$tmpd/real-shown")"
[[ "$out" == $'kind=ask\tslug=memo\tpath='"$w/.pistack/sessions/2026-12-09-memo-001-ASK.md" ]] ||
  fail "integration resolve reads the shown list ($out)"

set +e
bash "$RM" nope >/dev/null 2>&1
ec1=$?
bash "$RM" resolve >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec1" -eq 2 && "$ec2" -eq 2 ]] || fail "usage errors exit 2"

grep -qF 'request-menu.sh build' "$MODE" || fail "ichy-mode SKILL.md must build the list with request-menu.sh"
grep -qF 'request-menu.sh build --save' "$MODE" || fail "ichy-mode SKILL.md must save the shown list"
grep -qE 'request-menu\.sh resolve --answer "[^"]*" --from' "$MODE" || fail "ichy-mode SKILL.md must resolve answers from the saved list"

echo "test-request-menu: OK"
