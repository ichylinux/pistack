#!/usr/bin/env bash
# request-menu.sh build の番号と resolve の対応を、ASK 0/1/2件 × 振り返り 0/1件 × RETRO 0/1件 × 4状態で固定する。
# resume は未完了セッション全件を出し（再開する1件が先頭）、定型の 実装して / 仕様だけ先に は出さない。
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
R="/w/.pistack/retrospecives"
printf 'resume\treview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\n' "$S" >"$tmpd/pick-resume"
# resume のときの全件（list-open-sessions.sh の順。4列目は差し替え用の dirty / clean）
printf 'spec-pending\tbar\t%s/2026-12-02-bar-001-SPEC.md\tclean\nreview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\tdirty\nreview-open\tbaz\t%s/2026-11-30-baz-003-REVIEW.md\tclean\n' "$S" "$S" "$S" >"$tmpd/open"
printf 'choose\nreview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\tdirty\nspec-pending\tbar\t%s/2026-12-02-bar-001-SPEC.md\tclean\n' "$S" "$S" >"$tmpd/pick-choose"
printf 'busy\nbusy\treview-open\tfoo\t%s/2026-12-01-foo-002-REVIEW.md\th:o\n' "$S" >"$tmpd/pick-busy"
printf 'no open session\n' >"$tmpd/pick-none"
: >"$tmpd/asks-0"
printf '2026-12-09\t依頼なし一覧\t%s/2026-12-09-依頼なし一覧-001-ASK.md\n' "$S" >"$tmpd/asks-1"
printf '2026-12-09\tA\t%s/2026-12-09-a-003-ASK.md\n2026-12-08\tB\t%s/2026-12-08-b-001-ASK.md\n' "$S" "$S" >"$tmpd/asks-2"
: >"$tmpd/retro-0"
printf 'TARGET\tdone\t%s/2026-11-01-done-001-SPEC.md\nASK\tdone\t%s/2026-11-01-done-002-ASK.md\n' "$S" "$S" >"$tmpd/retro-1"
: >"$tmpd/retros-0"
printf '%s/2026-11-01-done-RETRO.md\n' "$R" >"$tmpd/retros-1"
printf '%s/2026-11-01-done-RETRO.md\n%s/2026-11-02-two-RETRO.md\n' "$R" "$R" >"$tmpd/retros-2"
printf '   \n\t\n' >"$tmpd/retros-blank"

# 消せる取りやめた ASK の有無（cleanup-reviews.sh のドライランの stdout）
printf '# dir: %s (dry-run)\nDELETE [ASK][done      ] %s/2026-11-01-done-002-ASK.md\nKEEP   [ASK][abandoned ] %s/2026-11-03-k-001-ASK.md  <- abandoned, but a phase ASK is kept (see 2026-11-03-k-001-ASK.md)\n' "$S" "$S" "$S" >"$tmpd/cleanup-0"
{ cat "$tmpd/cleanup-0"; printf 'DELETE [ASK][abandoned ] %s/2026-11-04-gone-001-ASK.md\n' "$S"; } >"$tmpd/cleanup-1"

menu() { # <cmd> <state> <k> <r> [args...] (env A=0|1|2|blank controls --retros-out, default 0)
  local cmd="$1" st="$2" k="$3" r="$4" a="${A:-0}"
  shift 4
  if [[ "$cmd" == "resolve" ]]; then
    bash "$RM" build --pick-out "$tmpd/pick-$st" --asks-out "$tmpd/asks-$k" --retro-out "$tmpd/retro-$r" \
      --retros-out "$tmpd/retros-$a" --cleanup-out "$tmpd/cleanup-${C:-0}" --open-out "$tmpd/open" --save "$tmpd/saved" >/dev/null
    bash "$RM" resolve "$@" --from "$tmpd/saved"
    return
  fi
  bash "$RM" "$cmd" --pick-out "$tmpd/pick-$st" --asks-out "$tmpd/asks-$k" --retro-out "$tmpd/retro-$r" \
    --retros-out "$tmpd/retros-$a" --cleanup-out "$tmpd/cleanup-${C:-0}" --open-out "$tmpd/open" "$@"
}
kinds() { menu build "$@" | sed '1d' | cut -f1,2 | tr '\t\n' ':,'; }

# AC-001 [unit]: ASK 0/1/2 × 振り返り 0/1 × 残っている RETRO 0/1 × 4状態の全48通り
for k in 0 1 2; do
  ask=""
  for ((i = 1; i <= k; i++)); do ask="${ask}$i:ask,"; done
  for r in 0 1; do
    for a in 0 1; do
      # resume: 未完了セッション全件。再開する1件が先頭。定型の 実装して / 仕様だけ先に は出さない
      want="$ask"
      n=$((k + 3))
      want="${want}$((k + 1)):resume,$((k + 2)):session,$((k + 3)):session,"
      if [[ "$r" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:retro,"; fi
      if [[ "$a" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:adr,"; fi
      got="$(A="$a" kinds resume "$k" "$r")"
      [[ "$got" == "$want" ]] || fail "resume k=$k r=$r a=$a: $got (want $want)"
      [[ "$(A="$a" menu build resume "$k" "$r" | head -1)" == "state=resume" ]] || fail "resume state line"
      # choose
      n=$((k + 2))
      want="${ask}$((k + 1)):session,$((k + 2)):session,"
      if [[ "$r" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:retro,"; fi
      if [[ "$a" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:adr,"; fi
      got="$(A="$a" kinds choose "$k" "$r")"
      [[ "$got" == "$want" ]] || fail "choose k=$k r=$r a=$a: $got (want $want)"
      # busy（pick-busy は保持中1件）
      n=$((k + 3))
      want="${ask}$((k + 1)):handoff,$((k + 2)):other-request,$((k + 3)):wait,"
      if [[ "$r" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:retro,"; fi
      if [[ "$a" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:adr,"; fi
      got="$(A="$a" kinds busy "$k" "$r")"
      [[ "$got" == "$want" ]] || fail "busy k=$k r=$r a=$a: $got (want $want)"
      # no open session
      n=$k
      want="$ask"
      if [[ "$r" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:retro,"; fi
      if [[ "$a" -eq 1 ]]; then n=$((n + 1)); want="${want}${n}:adr,"; fi
      if [[ -z "$want" ]]; then
        out="$(A="$a" menu build none "$k" "$r")"
        [[ "$out" == $'state=no open session\nprompt=free-text' ]] || fail "empty no-open-session menu ($out)"
      else
        got="$(A="$a" kinds none "$k" "$r")"
        [[ "$got" == "$want" ]] || fail "none k=$k r=$r a=$a: $got (want $want)"
      fi
    done
    # 全状態で a=0 の先行行（全5列）が変わらず、a=1 で末尾に <n>\tadr\tADRにまとめる\t\t だけが1行追加されること
    for st in resume choose busy none; do
      out0="$(A=0 menu build "$st" "$k" "$r")"
      out1="$(A=1 menu build "$st" "$k" "$r")"
      if [[ "$st" == "none" && "$k" -eq 0 && "$r" -eq 0 ]]; then
        [[ "$out0" == $'state=no open session\nprompt=free-text' ]] || fail "none 0/0/0 full ($out0)"
        [[ "$out1" == $'state=no open session\n1\tadr\tADRにまとめる\t\t' ]] || fail "none 0/0/1 full ($out1)"
      else
        prev_n="$(printf '%s\n' "$out0" | sed '1d' | wc -l)"
        prev_n="${prev_n//[[:space:]]/}"
        next_n=$((prev_n + 1))
        [[ "$out1" == "${out0}"$'\n'"${next_n}"$'\tadr\tADRにまとめる\t\t' ]] ||
          fail "$st k=$k r=$r full rows changed ($out1 vs $out0)"
      fi
    done
  done
done

# AC-001 [unit]: RETRO が複数行でも adr 行は末尾に1行だけ出て、空白のみは0件扱い
out="$(A=2 menu build none 0 0)"
[[ "$out" == $'state=no open session\n1\tadr\tADRにまとめる\t\t' ]] || fail "multiple retros still add one adr row ($out)"
out="$(A=blank menu build none 0 0)"
[[ "$out" == $'state=no open session\nprompt=free-text' ]] || fail "blank retros-out adds no adr row ($out)"
tail_two="$(A=1 menu build choose 0 1 | tail -2)"
[[ "$tail_two" == $'3\tretro\t振り返り\t\t\n4\tadr\tADRにまとめる\t\t' ]] ||
  fail "adr row follows retro row ($tail_two)"

# 消せる取りやめた ASK があるときだけ、全状態の最後に1行だけ足し、既存の行は変えない
for st in resume choose busy none; do
  for k in 0 1 2; do
    for r in 0 1; do
      for a in 0 1; do
        out0="$(A="$a" menu build "$st" "$k" "$r")"
        out1="$(C=1 A="$a" menu build "$st" "$k" "$r")"
        if [[ "$out0" == *$'\nprompt=free-text' ]]; then
          want=$'state=no open session\n1\tcleanup\t解決済みを掃除して\t\t'
          n=1
        else
          n="$(printf '%s\n' "$out0" | wc -l)"
          n="${n//[[:space:]]/}"
          want="$out0"$'\n'"$n"$'\tcleanup\t解決済みを掃除して\t\t'
        fi
        [[ "$out1" == "$want" ]] || fail "cleanup row $st k=$k r=$r a=$a ($out1)"
        out="$(C=1 A="$a" menu resolve "$st" "$k" "$r" --answer "$n")"
        [[ "$out" == $'kind=cleanup\tslug=\tpath=' ]] || fail "resolve the cleanup number $st ($out)"
      done
    done
  done
  out="$(menu resolve "$st" 0 0 --answer ' 解決済みを掃除して ')"
  [[ "$out" == $'kind=cleanup\tslug=\tpath=' ]] || fail "解決済みを掃除して by text in $st ($out)"
done

# resume・k=1・振り返りありで 2 は再開する1件、3 と 4 は他のセッション（一覧の順）、5 が振り返り
out="$(menu resolve resume 1 1 --answer 3)"
[[ "$out" == $'kind=session\tslug=bar\tpath='"$S/2026-12-02-bar-001-SPEC.md" ]] || fail "3 is the bar session ($out)"
out="$(menu resolve resume 1 1 --answer 4)"
[[ "$out" == $'kind=session\tslug=baz\tpath='"$S/2026-11-30-baz-003-REVIEW.md" ]] || fail "4 is the baz session ($out)"
out="$(menu resolve resume 1 1 --answer 5)"
[[ "$out" == $'kind=retro\tslug=\tpath=' ]] || fail "5 is retro ($out)"
out="$(menu resolve resume 1 1 --answer 2)"
[[ "$out" == $'kind=resume\tslug=foo\tpath='"$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "2 is resume ($out)"
# resume の自由記述は slug に一致しても依頼
out="$(menu resolve resume 1 1 --answer bar)"
[[ "$out" == $'kind=free-text\tslug=\tpath=' ]] || fail "free text in resume is the request ($out)"
# resume のセッション行の表示名（choose と同じ形）
rows="$(menu build resume 0 0 | sed 1d)"
[[ "$rows" == "1"$'\t'"resume"$'\t'"review-open foo dirty"$'\t'"foo"$'\t'"$S/2026-12-01-foo-002-REVIEW.md"$'\n'"2"$'\t'"session"$'\t'"spec-pending bar clean"$'\t'"bar"$'\t'"$S/2026-12-02-bar-001-SPEC.md"$'\n'"3"$'\t'"session"$'\t'"review-open baz clean"$'\t'"baz"$'\t'"$S/2026-11-30-baz-003-REVIEW.md" ]] ||
  fail "resume session rows ($rows)"
grep -qxE 'implement|spec-only' <<<"$(menu build resume 2 1 | cut -f2)" && fail "resume must not list implement / spec-only"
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
# AC-003 [unit]: ADRにまとめる の番号解決・自由記述解決（全状態・前後空白・空一覧・choose の競合優先）
out="$(A=1 menu resolve resume 1 1 --answer 6)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "6 is adr in resume k=1 r=1 a=1 ($out)"
out="$(A=1 menu resolve resume 1 0 --answer 5)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "5 is adr in resume k=1 r=0 a=1 ($out)"
out="$(A=1 menu resolve choose 0 1 --answer 4)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "4 is adr in choose k=0 r=1 a=1 ($out)"
out="$(A=1 menu resolve busy 0 0 --answer 4)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "4 is adr in busy k=0 r=0 a=1 ($out)"
out="$(A=1 menu resolve busy 0 1 --answer 5)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "5 is adr in busy k=0 r=1 a=1 ($out)"
out="$(A=1 menu resolve none 0 0 --answer 1)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "1 is adr in none k=0 r=0 a=1 ($out)"
out="$(menu resolve choose 0 0 --answer ADRにまとめる)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "ADRにまとめる by text wins in choose ($out)"
out="$(menu resolve choose 0 0 --answer '  ADRにまとめる  ')"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "trimmed ADRにまとめる by text in choose ($out)"
out="$(menu resolve resume 0 0 --answer '  ADRにまとめる  ')"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "trimmed ADRにまとめる by text in resume ($out)"
out="$(menu resolve busy 0 0 --answer ADRにまとめる)"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "ADRにまとめる by text in busy ($out)"
printf 'choose\nreview-open\tADRにまとめる\t%s/2026-12-01-ADRにまとめる-001-REVIEW.md\tdirty\n' "$S" >"$tmpd/pick-choose-adrslug"
bash "$RM" build --pick-out "$tmpd/pick-choose-adrslug" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" \
  --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-${C:-0}" --save "$tmpd/saved-adrslug" >/dev/null
out="$(bash "$RM" resolve --answer ADRにまとめる --from "$tmpd/saved-adrslug")"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "ADRにまとめる text beats session slug in choose ($out)"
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
# 複数の番号は、どの状態でも、範囲外の番号を含んでも multiple で exit 1。1件も選ばない
for st in resume choose busy none; do
  for ans in '1,2' '1, 2' ' 1,2,3 ' '1、2' '1，2' '1・2' '1と2' '1 2' '1. 2.' '1-3' '1〜3' '1,99' '1　3' '1、　3' '　1,3　'; do
    for loc in C "${LC_ALL:-${LANG:-C}}"; do
      set +e
      out="$(LC_ALL="$loc" menu resolve "$st" 2 1 --answer "$ans")"
      ec=$?
      set -e
      [[ "$ec" -eq 1 && "$out" == multiple ]] || fail "several numbers are an error ($st '$ans' $loc: $ec $out)"
    done
  done
done
# 番号1つと、数字を含む文は従来どおり
out="$(menu resolve none 2 1 --answer '2.')"
[[ "$out" == kind=ask$'\t'* ]] || fail "one number still selects its row ($out)"
# 番号1つの前後の全角空白は、ロケールに依らず落としてその番号の行にする
want2="$(menu resolve none 2 1 --answer 2)"
want2dot="$(menu resolve none 2 1 --answer '2.')"
wide=$'\xe3\x80\x80'
for loc in C "${LC_ALL:-${LANG:-C}}"; do
  for ans in "${wide}2" "2${wide}" "${wide}2${wide}" " ${wide}2${wide} "; do
    out="$(LC_ALL="$loc" menu resolve none 2 1 --answer "$ans")"
    [[ "$out" == "$want2" ]] || fail "fullwidth-padded 2 is row 2 ($loc '$ans' $out)"
  done
  out="$(LC_ALL="$loc" menu resolve none 2 1 --answer "${wide}2.")"
  [[ "$out" == "$want2dot" ]] || fail "fullwidth-padded 2. is row 2 ($loc $out)"
done
set +e
out="$(LC_ALL=C menu resolve resume 0 0 --answer "${wide}9")"
ec=$?
set -e
[[ "$ec" -eq 1 && "$out" == reprompt ]] || fail "fullwidth-padded missing number reprompts ($ec $out)"
out="$(LC_ALL=C menu resolve none 2 1 --answer ' 2 ')"
[[ "$out" == "$want2" ]] || fail "halfwidth-padded 2 is still row 2 ($out)"
for ans in '1,2 の表示を直して' 'ポート 80, 443 を開ける'; do
  out="$(menu resolve none 2 1 --answer "$ans")"
  [[ "$out" == $'kind=free-text\tslug=\tpath=' ]] || fail "text with numbers is a request ('$ans' $out)"
done
out="$(menu resolve none 0 0 --answer "ログイン画面を直して")"
[[ "$out" == $'kind=free-text\tslug=\tpath=' ]] || fail "free text is the request ($out)"
out="$(menu resolve busy 0 1 --answer 1)"
[[ "$out" == $'kind=handoff\tslug=foo\tpath='"$S/2026-12-01-foo-002-REVIEW.md" ]] || fail "busy 1 is handoff ($out)"
out="$(menu resolve busy 0 1 --answer 3)"
[[ "$out" == $'kind=wait\tslug=\tpath=' ]] || fail "busy 3 is wait ($out)"

# --kinds は指定した種別の行だけを出し、番号を詰めて、保存一覧も同じにする
only=ask,resume,session
for st in resume choose busy none; do
  full="$(C=1 A=1 menu build "$st" 2 1)"
  out="$(C=1 A=1 menu build "$st" 2 1 --kinds "$only" --save "$tmpd/filtered")"
  want="$(printf '%s\n' "$full" | awk -F'\t' -v OFS='\t' 'NR == 1 { print; next } $2 == "ask" || $2 == "resume" || $2 == "session" { $1 = ++n; print }')"
  [[ "$out" == "$want" ]] || fail "--kinds rows $st ($out)"
  [[ "$(cat "$tmpd/filtered")" == "$out" ]] || fail "--kinds saved list $st"
done
out="$(C=1 A=1 menu build busy 0 1 --kinds "$only")"
[[ "$out" == $'state=busy\nprompt=free-text' ]] || fail "--kinds with no kept row ($out)"
for bad in '' nope 'ask,' 'ask,nope' 'ask resume'; do
  set +e
  menu build none 0 0 --kinds "$bad" >/dev/null 2>&1
  ec=$?
  set -e
  [[ "$ec" -eq 2 ]] || fail "bad --kinds '$bad' exits 2 ($ec)"
done
set +e
bash "$RM" resolve --answer 1 --from "$tmpd/filtered" --kinds "$only" >/dev/null 2>&1
ec=$?
set -e
[[ "$ec" -eq 2 ]] || fail "resolve does not take --kinds ($ec)"

# build --save は stdout と同じ一覧を保存する
out="$(bash "$RM" build --pick-out "$tmpd/pick-resume" --asks-out "$tmpd/asks-1" --retro-out "$tmpd/retro-1" --retros-out "$tmpd/retros-1" --cleanup-out "$tmpd/cleanup-${C:-0}" --open-out "$tmpd/open" --save "$tmpd/shown")"
[[ "$out" == "$(cat "$tmpd/shown")" ]] || fail "build --save writes the shown list"
# 提示したあとで ASK や RETRO が消えても、resolve は提示した一覧で解決する
: >"$tmpd/asks-1"
: >"$tmpd/retros-1"
out="$(bash "$RM" resolve --answer 4 --from "$tmpd/shown")"
[[ "$out" == $'kind=session\tslug=baz\tpath='"$S/2026-11-30-baz-003-REVIEW.md" ]] || fail "4 stays the baz session after the inputs change ($out)"
out="$(bash "$RM" resolve --answer 6 --from "$tmpd/shown")"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "6 stays the shown adr row after retros vanish ($out)"
out="$(bash "$RM" resolve --answer 1 --from "$tmpd/shown")"
[[ "$out" == $'kind=ask\tslug=依頼なし一覧\tpath='"$S/2026-12-09-依頼なし一覧-001-ASK.md" ]] || fail "1 stays the shown ASK row ($out)"
printf '2026-12-09\t依頼なし一覧\t%s/2026-12-09-依頼なし一覧-001-ASK.md\n' "$S" >"$tmpd/asks-1"
printf '%s/2026-11-01-done-RETRO.md\n' "$R" >"$tmpd/retros-1"
# 行の無い一覧を保存したときは、番号は出し直し、ADRにまとめる は adr、その他の自由記述は依頼
bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-${C:-0}" --save "$tmpd/empty" >/dev/null
set +e
out="$(bash "$RM" resolve --answer 1 --from "$tmpd/empty")"
ec=$?
set -e
[[ "$ec" -eq 1 && "$out" == reprompt ]] || fail "a number on an empty saved list reprompts ($ec $out)"
out="$(bash "$RM" resolve --answer ADRにまとめる --from "$tmpd/empty")"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "ADRにまとめる on an empty saved list ($out)"
out="$(bash "$RM" resolve --answer $'\t ADRにまとめる \t' --from "$tmpd/empty")"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] || fail "trimmed ADRにまとめる on an empty saved list ($out)"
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
bash "$RM" resolve --answer 1 --from "$tmpd/shown" --open-out "$tmpd/open" >/dev/null 2>&1
ec5=$?
bash "$RM" resolve --answer 1 --from "$tmpd/shown" --retros-out "$tmpd/retros-0" >/dev/null 2>&1
ec6=$?
bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" --retros-out "$tmpd/no-such-retros" --cleanup-out "$tmpd/cleanup-${C:-0}" >/dev/null 2>&1
ec7=$?
bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" --retros-out "" --cleanup-out "$tmpd/cleanup-${C:-0}" >/dev/null 2>&1
ec8=$?
printf 'not a list\n' >"$tmpd/bad"
bash "$RM" resolve --answer 1 --from "$tmpd/bad" >/dev/null 2>&1
ec4=$?
set -e
[[ "$ec1" -eq 2 ]] || fail "a missing saved list exits 2 ($ec1)"
[[ "$ec2" -eq 2 ]] || fail "resolve without --from exits 2 ($ec2)"
[[ "$ec3" -eq 2 ]] || fail "resolve does not take input options ($ec3)"
[[ "$ec4" -eq 3 ]] || fail "a file that is not a saved list exits 3 ($ec4)"
[[ "$ec5" -eq 2 ]] || fail "resolve does not take --open-out ($ec5)"
[[ "$ec6" -eq 2 ]] || fail "resolve does not take --retros-out ($ec6)"
[[ "$ec7" -eq 3 ]] || fail "build with unreadable --retros-out exits 3 ($ec7)"
[[ "$ec8" -eq 3 ]] || fail "build with empty --retros-out exits 3 ($ec8)"

# AC-001 [unit]: 保持中（held）の claim がある ASK 行だけに（保持 host:owner）が付く
mkdir -p "$tmpd/asksess" "$tmpd/claims"
printf '2026-12-09\tMemo\t%s/asksess/2026-12-09-memo-001-ASK.md\n' "$tmpd" >"$tmpd/asks-claim"
claim_build() { # [env assignments...]
  env "$@" bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-claim" --retro-out "$tmpd/retro-0" \
    --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-0"
}
write_claim() { # <file> <host> <owner> <pid> <heartbeat> <child>
  printf 'host=%s\nowner=%s\npid=%s\nstarted_at=1\nheartbeat_at=%s\nchild_running=%s\n' "$2" "$3" "$4" "$5" "$6" >"$1"
}
rm -f "$tmpd/claims/memo.claim"
out="$(claim_build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$tmpd/asksess/2026-12-09-memo-001-ASK.md" ]] ||
  fail "ASK without claim ($out)"
write_claim "$tmpd/claims/memo.claim" otherhost other-owner 999999 "$(date +%s)" 0
out="$(claim_build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）（保持 otherhost:other-owner）\tmemo\t'"$tmpd/asksess/2026-12-09-memo-001-ASK.md" ]] ||
  fail "ASK with held claim ($out)"
write_claim "$tmpd/claims/memo.claim" otherhost self-owner 999999 "$(date +%s)" 0
out="$(env -u CURSOR_SESSION_ID PI_SESSION_ID=self-owner bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-claim" --retro-out "$tmpd/retro-0" --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-0")"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$tmpd/asksess/2026-12-09-memo-001-ASK.md" ]] ||
  fail "ASK with own claim must not show held ($out)"
write_claim "$tmpd/claims/memo.claim" otherhost other-owner 999999 1 0
out="$(claim_build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$tmpd/asksess/2026-12-09-memo-001-ASK.md" ]] ||
  fail "ASK with stale claim must not show held ($out)"

# AC-002 [unit]: 保持中と非保持の ASK が混在しても、種別・番号・順・slug・パス・resolve は変わらず、保持中の行だけに付く
printf '2026-12-09\tMemo\t%s/asksess/2026-12-09-memo-001-ASK.md\n2026-12-08\tOther\t%s/asksess/2026-12-08-other-001-ASK.md\n' "$tmpd" "$tmpd" >"$tmpd/asks-claim2"
write_claim "$tmpd/claims/memo.claim" otherhost other-owner 999999 "$(date +%s)" 0
rm -f "$tmpd/claims/other.claim"
out="$(bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-claim2" --retro-out "$tmpd/retro-0" --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-0" --save "$tmpd/claims-shown")"
want="state=no open session"$'\n'"1"$'\t'"ask"$'\t'"タスクメモ「Memo」（2026-12-09）（保持 otherhost:other-owner）"$'\t'"memo"$'\t'"$tmpd/asksess/2026-12-09-memo-001-ASK.md"
want="$want"$'\n'"2"$'\t'"ask"$'\t'"タスクメモ「Other」（2026-12-08）"$'\t'"other"$'\t'"$tmpd/asksess/2026-12-08-other-001-ASK.md"
[[ "$out" == "$want" ]] || fail "mixed held ASK rows ($out)"
[[ "$(cat "$tmpd/claims-shown")" == "$out" ]] || fail "held ASK saved list ($(cat "$tmpd/claims-shown"))"
out="$(bash "$RM" resolve --answer 1 --from "$tmpd/claims-shown")"
[[ "$out" == $'kind=ask\tslug=memo\tpath='"$tmpd/asksess/2026-12-09-memo-001-ASK.md" ]] || fail "resolve held ASK row ($out)"
out="$(bash "$RM" resolve --answer 2 --from "$tmpd/claims-shown")"
[[ "$out" == $'kind=ask\tslug=other\tpath='"$tmpd/asksess/2026-12-08-other-001-ASK.md" ]] || fail "resolve unheld ASK row ($out)"
rm -f "$tmpd/claims/memo.claim"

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

# 実スクリプトでの統合: 未完了2件で片方だけ dirty → resume。先頭が dirty、2行目が clean
w2="$tmpd/real2"
mkdir -p "$w2/.pistack/sessions" "$w2/src"
(cd "$w2" && git init -q && git config user.email t@t && git config user.name t)
echo base >"$w2/src/a.txt"
echo base >"$w2/src/b.txt"
(cd "$w2" && git add src && git commit -qm init)
spec() { # <file> <title> <slug> <cited path>
  cat >"$w2/.pistack/sessions/$1" <<SPEC
---
title: "$2"
slug: "$2"
number: 001
date: 2026-12-0${3}
status: ready
supersedes: []
---

## 9. 実装メモ

- 変更ファイル: $4
SPEC
}
spec 2026-12-01-old-001-SPEC.md old 1 src/a.txt
spec 2026-12-02-new-001-SPEC.md new 2 src/b.txt
(cd "$w2" && git add -f .pistack && git commit -qm sessions)
echo changed >"$w2/src/a.txt"
out="$(cd "$w2" && bash "$RM" build)"
want="state=resume"$'\n'"1"$'\t'"resume"$'\t'"spec-pending old dirty"$'\t'"old"$'\t'"$w2/.pistack/sessions/2026-12-01-old-001-SPEC.md"
want="$want"$'\n'"2"$'\t'"session"$'\t'"spec-pending new clean"$'\t'"new"$'\t'"$w2/.pistack/sessions/2026-12-02-new-001-SPEC.md"
[[ "$out" == "$want" ]] || fail "integration resume build ($out)"

# 印は pick-resume-session.sh と同じ規則: 再開ファイル1件の引用だけを見る。
# aa は SPEC が src/a.txt を引用（dirty）。bb は 001-SPEC が src/b.txt を引用するが、
# 再開ファイルの 002-REVIEW は src/other.txt だけを引用する（clean）。
w3="$tmpd/real3"
mkdir -p "$w3/.pistack/sessions" "$w3/src"
(cd "$w3" && git init -q && git config user.email t@t && git config user.name t)
for f in a b other; do echo base >"$w3/src/$f.txt"; done
cat >"$w3/.pistack/sessions/2026-12-01-aa-001-SPEC.md" <<'SPEC'
---
title: "aa"
slug: "aa"
number: 001
date: 2026-12-01
status: ready
supersedes: []
---

## 9. 実装メモ

- 変更ファイル: src/a.txt
SPEC
cat >"$w3/.pistack/sessions/2026-12-02-bb-001-SPEC.md" <<'SPEC'
---
title: "bb"
slug: "bb"
number: 001
date: 2026-12-02
status: implemented
supersedes: []
---

## 9. 実装メモ

- 変更ファイル: src/b.txt
SPEC
cat >"$w3/.pistack/sessions/2026-12-02-bb-002-REVIEW.md" <<'REVIEW'
---
title: "bb"
number: 002
date: 2026-12-02
status: open
---

## 指摘事項

### R-001 [medium] x
- 観点: correctness
- 場所: src/other.txt:1
- 問題: x
- 状態: open
REVIEW
(cd "$w3" && git add -A && git commit -qm init)
echo changed >"$w3/src/a.txt"
echo changed >"$w3/src/b.txt"
out="$(cd "$w3" && bash "$RM" build)"
want="state=resume"$'\n'"1"$'\t'"resume"$'\t'"spec-pending aa dirty"$'\t'"aa"$'\t'"$w3/.pistack/sessions/2026-12-01-aa-001-SPEC.md"
want="$want"$'\n'"2"$'\t'"session"$'\t'"review-open bb clean"$'\t'"bb"$'\t'"$w3/.pistack/sessions/2026-12-02-bb-002-REVIEW.md"
[[ "$out" == "$want" ]] || fail "integration resume mark follows pick rule ($out)"
pick="$(cd "$w3" && bash "$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh")"
[[ "$pick" == $'resume\tspec-pending\taa\t'"$w3/.pistack/sessions/2026-12-01-aa-001-SPEC.md" ]] ||
  fail "pick agrees with the list ($pick)"

# AC-003 [integration]: 実スクリプトで claims/<slug>.claim が held のときだけ保持元が付く
w7="$tmpd/real7"
mkdir -p "$w7/.pistack/sessions" "$w7/.pistack/claims"
(cd "$w7" && git init -q)
cat >"$w7/.pistack/sessions/2026-12-09-memo-001-ASK.md" <<'ASK'
---
title: "Memo"
slug: "memo"
number: 001
date: 2026-12-09
status: in-progress
---
ASK
write_claim "$w7/.pistack/claims/memo.claim" otherhost other-owner 999999 "$(date +%s)" 0
out="$(cd "$w7" && bash "$RM" build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）（保持 otherhost:other-owner）\tmemo\t'"$w7/.pistack/sessions/2026-12-09-memo-001-ASK.md" ]] ||
  fail "integration held ASK row ($out)"
rm -f "$w7/.pistack/claims/memo.claim"
out="$(cd "$w7" && bash "$RM" build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$w7/.pistack/sessions/2026-12-09-memo-001-ASK.md" ]] ||
  fail "integration ASK row after claim removed ($out)"
write_claim "$w7/.pistack/claims/memo.claim" otherhost other-owner 999999 1 0
out="$(cd "$w7" && bash "$RM" build)"
[[ "$out" == $'state=no open session\n1\task\tタスクメモ「Memo」（2026-12-09）\tmemo\t'"$w7/.pistack/sessions/2026-12-09-memo-001-ASK.md" ]] ||
  fail "integration stale claim adds no held label ($out)"

# AC-002 [integration]: 実スクリプトの list-retros.sh 連携（retrospecives 不在・空ディレクトリ・RETRO 1件・symlink 時は adr 行だけ省略）
w4="$tmpd/real4"
mkdir -p "$w4/.pistack/sessions"
(cd "$w4" && git init -q)
out="$(cd "$w4" && bash "$RM" build)"
[[ "$out" == $'state=no open session\nprompt=free-text' ]] ||
  fail "integration missing retrospecives dir ($out)"
mkdir -p "$w4/.pistack/retrospecives"
out="$(cd "$w4" && bash "$RM" build)"
[[ "$out" == $'state=no open session\nprompt=free-text' ]] ||
  fail "integration empty retrospecives dir ($out)"
printf '# RETRO\n' >"$w4/.pistack/retrospecives/2026-12-10-sample-RETRO.md"
out="$(cd "$w4" && bash "$RM" build --save "$tmpd/real4-shown")"
[[ "$out" == $'state=no open session\n1\tadr\tADRにまとめる\t\t' ]] ||
  fail "integration 1 retro adds adr row ($out)"
out="$(cd "$w4" && bash "$RM" resolve --answer 1 --from "$tmpd/real4-shown")"
[[ "$out" == $'kind=adr\tslug=\tpath=' ]] ||
  fail "integration resolve adr row ($out)"
ln -s "$w4/.pistack/retrospecives/2026-12-10-sample-RETRO.md" "$w4/.pistack/retrospecives/2026-12-11-sym-RETRO.md"
out_sym="$(cd "$w4" && bash "$RM" build --save "$tmpd/real4-sym-save" 2>"$tmpd/real4-sym.err")"
[[ "$out_sym" == $'state=no open session\nprompt=free-text' ]] ||
  fail "integration symlink retro must omit adr row and exit 0 ($out_sym)"
[[ "$(cat "$tmpd/real4-sym-save")" == "$out_sym" ]] ||
  fail "integration symlink retro must still write --save"
grep -qF 'refusing symlink' "$tmpd/real4-sym.err" ||
  fail "integration symlink retro must keep list-retros stderr ($(cat "$tmpd/real4-sym.err"))"

# .pistack 自体が symlink のリポジトリでも一覧全体は失敗せず、他行は出したまま adr 行だけを省く
ext_pistack="$tmpd/ext-pistack"
mkdir -p "$ext_pistack/sessions"
w5="$tmpd/real5"
mkdir -p "$w5"
(cd "$w5" && git init -q)
ln -s "$ext_pistack" "$w5/.pistack"
out_p0="$(cd "$w5" && bash "$RM" build 2>"$tmpd/real5-empty.err")"
[[ "$out_p0" == $'state=no open session\nprompt=free-text' ]] ||
  fail "integration symlink .pistack with no retro must exit 0 ($out_p0)"
grep -qF 'refusing symlink' "$tmpd/real5-empty.err" ||
  fail "integration symlink .pistack must keep list-retros stderr ($(cat "$tmpd/real5-empty.err"))"
mkdir -p "$ext_pistack/retrospecives"
printf '# RETRO\n' >"$ext_pistack/retrospecives/2026-12-10-sample-RETRO.md"
cat >"$ext_pistack/sessions/2026-12-12-symask-001-ASK.md" <<'ASK'
---
title: "SymAsk"
slug: "symask"
number: 001
date: 2026-12-12
status: in-progress
---
ASK
out_p1="$(cd "$w5" && bash "$RM" build --save "$tmpd/real5-shown" 2>"$tmpd/real5-ask.err")"
[[ "$out_p1" == $'state=no open session\n1\task\tタスクメモ「SymAsk」（2026-12-12）\tsymask\t'"$w5/.pistack/sessions/2026-12-12-symask-001-ASK.md" ]] ||
  fail "integration symlink .pistack must show non-adr rows and omit adr ($out_p1)"
[[ "$(cat "$tmpd/real5-shown")" == "$out_p1" ]] ||
  fail "integration symlink .pistack must write --save"
grep -qF 'refusing symlink' "$tmpd/real5-ask.err" ||
  fail "integration symlink .pistack with ask must keep stderr ($(cat "$tmpd/real5-ask.err"))"

# 実スクリプトでの統合: 判定は cleanup-reviews.sh のドライランに従う
w6="$tmpd/real6"
mkdir -p "$w6/.pistack/sessions"
g6() { git -C "$w6" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
git init -q "$w6"
printf -- '---\ntitle: "gone"\nstatus: abandoned\n---\n' >"$w6/.pistack/sessions/2026-12-12-gone-001-ASK.md"
out="$(cd "$w6" && bash "$RM" build)"
[[ "$out" == $'state=no open session\nprompt=free-text' ]] || fail "an untracked abandoned ASK adds no row ($out)"
g6 add -A && g6 commit -qm init
out="$(cd "$w6" && bash "$RM" build)"
[[ "$out" == $'state=no open session\n1\tcleanup\t解決済みを掃除して\t\t' ]] || fail "a committed abandoned ASK adds the row ($out)"

set +e
bash "$RM" build --pick-out "$tmpd/pick-none" --asks-out "$tmpd/asks-0" --retro-out "$tmpd/retro-0" --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/none" >/dev/null 2>&1
[[ $? -eq 3 ]] || fail "an unreadable --cleanup-out exits 3"
bash "$RM" nope >/dev/null 2>&1
ec1=$?
bash "$RM" resolve >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec1" -eq 2 && "$ec2" -eq 2 ]] || fail "usage errors exit 2"

grep -qF 'request-menu.sh build' "$MODE" || fail "ichy-mode SKILL.md must build the list with request-menu.sh"
grep -qF 'request-menu.sh build --save' "$MODE" || fail "ichy-mode SKILL.md must save the shown list"
grep -qE 'request-menu\.sh resolve --answer "[^"]*" --from' "$MODE" || fail "ichy-mode SKILL.md must resolve answers from the saved list"

# AC-004 [doc]: SKILL.md に保持中の ASK 行のラベル、held のみ対象、選んでも止まることが書かれている
grep -qF '（保持 <host>:<owner>）' "$MODE" || fail "ichy-mode SKILL.md must document the held ASK label"
grep -qF 'claim_classify' "$MODE" && grep -qF '`held`' "$MODE" || fail "ichy-mode SKILL.md must say held is judged by claim_classify"
grep -qF '`own` と `stale` と claim が無いときは付けない' "$MODE" || fail "ichy-mode SKILL.md must say own/stale/absent are not held"
grep -qF '保持中の ASK 行を選んだときも `acquire --steal` せず止まる' "$MODE" || fail "ichy-mode SKILL.md must say selecting a held ASK row stops without --steal"

# 保持者のハーネス: claim にあれば host/harness:owner を出す。--pick-out の保持者と claim が合わなければそのまま
write_claim "$tmpd/claims/memo.claim" dev-pc other-owner 999999 "$(date +%s)" 0
printf 'harness=claude\n' >>"$tmpd/claims/memo.claim"
out="$(claim_build)"
[[ "$out" == *'（保持 dev-pc/claude:other-owner）'* ]] || fail "ASK holder with a harness ($out)"
printf 'busy\nbusy\tready\tmemo\t%s/asksess/2026-12-09-memo-002-SPEC.md\tdev-pc:other-owner\nbusy\tready\tnone\t%s/asksess/2026-12-09-none-001-SPEC.md\th:o\n' \
  "$tmpd" "$tmpd" >"$tmpd/pick-held"
: >"$tmpd/asks-none"
handoff() {
  bash "$RM" build --pick-out "$tmpd/pick-held" --asks-out "$tmpd/asks-none" --retro-out "$tmpd/retro-0" \
    --retros-out "$tmpd/retros-0" --cleanup-out "$tmpd/cleanup-0" | awk -F'\t' '$2 == "handoff" { print $3 }'
}
out="$(handoff)"
[[ "$out" == $'引き継ぐ ready memo（保持 dev-pc/claude:other-owner）\n引き継ぐ ready none（保持 h:o）' ]] || fail "handoff holder with a harness ($out)"
write_claim "$tmpd/claims/memo.claim" dev-pc other-owner 999999 "$(date +%s)" 0
out="$(handoff)"
[[ "$out" == '引き継ぐ ready memo（保持 dev-pc:other-owner）'* ]] || fail "handoff holder without a harness ($out)"
write_claim "$tmpd/claims/memo.claim" dev-pc next-owner 999999 "$(date +%s)" 0
printf 'harness=claude\n' >>"$tmpd/claims/memo.claim"
out="$(handoff)"
[[ "$out" == '引き継ぐ ready memo（保持 dev-pc:other-owner）'* ]] || fail "handoff holder that changed ($out)"
rm -f "$tmpd/claims/memo.claim"

echo "test-request-menu: OK"
