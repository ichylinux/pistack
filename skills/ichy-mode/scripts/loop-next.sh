#!/usr/bin/env bash
# Decide the next step of the review -> fix -> re-review loop, on one line.
#
#   loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once>
#     --slug <slug> [--start <REVIEW>] [--latest <REVIEW>] [--prev <REVIEW>]
#     [--max-rounds <n>] [dir]
#
# stdout: next=<fix|retro|stop-regression|stop-question|stop-no-progress|
#         stop-max-rounds|stop-not-in-loop|stop-unclosed> TAB round=<n>
#         TAB latest=<absolute path> TAB reason=<one line>
#
# --latest defaults to the newest non-superseded REVIEW of the slug
# (latest-session-file.sh). --start is the REVIEW the loop began with; it
# defaults to the oldest REVIEW of the slug (a review-open resume passes the
# resume file). round is the number of REVIEWs of the slug from --start to
# --latest by NNN, superseded ones included. --prev defaults to the REVIEW
# just before --latest in that range.
#
# Rules, first match wins:
#   regression in latest                  -> stop-regression
#   request fix-once                      -> stop-not-in-loop
#   unclosed comment or fence in latest   -> stop-unclosed
#   must-fix in latest, round > max       -> stop-max-rounds (max defaults to 3)
#   a must-fix in latest whose "- 前回: R-###" names a finding of --prev
#   whose severity is not low or info     -> stop-no-progress
#   must-fix in latest                    -> fix
#   question in latest                    -> stop-question
#   request resume and round 1            -> stop-not-in-loop (no loop was entered)
#   otherwise                             -> retro
# A must-fix block of a re-review without a "- 前回:" line is treated as
# "なし" and warned on stderr.
# Exit: 0 printed / 1 no REVIEW or bad input / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") --request <implement|review-fix|session-complete|resume|fix-once> --slug <slug> [--start <REVIEW>] [--latest <REVIEW>] [--prev <REVIEW>] [--max-rounds <n>] [dir]" >&2
  exit 2
}

die() {
  echo "loop-next: $*" >&2
  exit 1
}

request=""
slug=""
start=""
latest=""
prev=""
max_rounds=3
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --request | --slug | --start | --latest | --prev | --max-rounds)
      [[ $# -ge 2 && -n "$2" ]] || usage
      case "$1" in
        --request) request="$2" ;;
        --slug) slug="$2" ;;
        --start) start="$2" ;;
        --latest) latest="$2" ;;
        --prev) prev="$2" ;;
        --max-rounds) max_rounds="$2" ;;
      esac
      shift 2
      ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      [[ -z "$dir" ]] || usage
      dir="${1%/}"
      shift
      ;;
  esac
done
case "$request" in
  implement | review-fix | session-complete | resume | fix-once) ;;
  *) usage ;;
esac
[[ -n "$slug" ]] || usage
[[ "$max_rounds" =~ ^[0-9]+$ ]] || usage

case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
[[ -d "$dir" ]] || die "not found: $dir"
dir="$(cd "$dir" && pwd -P)"

here="${BASH_SOURCE[0]%/*}"
cleanup_dir="$here/../../ichy-cleanup/scripts"
list_findings="$here/../../ichy-fix/scripts/list-findings.sh"
source "$cleanup_dir/session-classify.sh"

abs_path() {
  local p="$1"
  [[ -f "$p" ]] || die "not found: $p"
  printf '%s/%s\n' "$(cd "$(dirname "$p")" && pwd -P)" "${p##*/}"
}

seq_of() {
  parse_session "$1" || die "not a session file: $1"
  [[ "$SESSION_SLUG" == "$slug" && "$SESSION_KIND" == "REVIEW" ]] || die "not a REVIEW of $slug: $1"
  printf '%d\n' "$((10#$SESSION_SEQ))"
}

if [[ -z "$latest" ]]; then
  latest="$(bash "$cleanup_dir/latest-session-file.sh" --slug "$slug" --kind REVIEW "$dir" 2>/dev/null)" ||
    die "no REVIEW for slug: $slug"
fi
latest="$(abs_path "$latest")"
latest_seq="$(seq_of "$latest")"

# REVIEWs of the slug, oldest first by NNN.
reviews=()
shopt -s nullglob
for f in "$dir"/*-REVIEW.md; do
  parse_session "$f" || continue
  [[ "$SESSION_SLUG" == "$slug" ]] || continue
  reviews+=("$((10#$SESSION_SEQ))"$'\t'"$f")
done
shopt -u nullglob
sorted="$(printf '%s\n' ${reviews[@]+"${reviews[@]}"} | sort -n -k1,1)"

if [[ -n "$start" ]]; then
  start="$(abs_path "$start")"
  start_seq="$(seq_of "$start")"
else
  start_seq="$(printf '%s\n' "$sorted" | head -n 1 | cut -f1)"
fi
((start_seq <= latest_seq)) || die "--start is newer than --latest"

round=0
auto_prev=""
while IFS=$'\t' read -r n f; do
  [[ -n "$n" ]] || continue
  ((n >= start_seq && n <= latest_seq)) || continue
  round=$((round + 1))
  if ((n < latest_seq)); then
    auto_prev="$f"
  fi
done <<<"$sorted"
((round >= 1)) || round=1

if [[ -n "$prev" ]]; then
  prev="$(abs_path "$prev")"
  seq_of "$prev" >/dev/null
elif [[ -n "$auto_prev" ]]; then
  prev="$auto_prev"
fi

emit() {
  printf 'next=%s\tround=%s\tlatest=%s\treason=%s\n' "$1" "$round" "$latest" "$2"
  exit 0
}

state_line="$(bash "$cleanup_dir/review-state.sh" "$latest")"
field() {
  printf '%s\n' "$state_line" | tr '\t' '\n' | sed -n "s/^$1=//p"
}
state="$(field state)"
must_fix="$(field must_fix)"
question="$(field question)"
regression="$(field regression)"

((regression == 0)) || emit stop-regression "regression ${regression} in latest REVIEW"
[[ "$request" != "fix-once" ]] || emit stop-not-in-loop "fix-once runs fix once and stops"
[[ "$state" != "unclosed" ]] || emit stop-unclosed "latest REVIEW has an unclosed comment or code fence"

# Each block's "- 前回:" value, outside comments and fences.
prev_refs() {
  awk '
    BEGIN { region = "normal" }
    function out() { if (id != "") printf "%s\t%s\t%s\n", id, (has ? ref : "-"), "" ; id = "" }
    {
      sub(/\r$/, "")
      if (region == "comment") { if ($0 ~ /-->/) region = "normal"; next }
      if (region == "fence") { if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = "normal"; next }
      if ($0 ~ /<!--/) { region = "comment"; if ($0 ~ /-->/) region = "normal"; next }
      if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) { region = "fence"; next }
      if ($0 ~ /^### R-[0-9]+ \[/) {
        out()
        id = $0; sub(/^### /, "", id); sub(/[ \t].*/, "", id)
        has = 0; ref = ""
        next
      }
      if ($0 ~ /^## /) { out(); next }
      if (id != "" && $0 ~ /^[ \t]*- 前回:/) {
        has = 1
        ref = $0; sub(/^[ \t]*- 前回:[ \t]*/, "", ref); gsub(/[*`_]/, "", ref); sub(/[ \t]+$/, "", ref)
      }
    }
    END { out() }
  ' "$1"
}

if ((must_fix > 0)); then
  ((round <= max_rounds)) || emit stop-max-rounds "must-fix ${must_fix} remains after ${max_rounds} rounds"
  if [[ -n "$prev" ]]; then
    prev_must=" "
    while IFS=$'\t' read -r pid psev _rest; do
      [[ -n "$pid" ]] || continue
      case "$(printf '%s' "$psev" | tr '[:upper:]' '[:lower:]')" in
        low | info) ;;
        *) prev_must+="$pid " ;;
      esac
    done < <(bash "$list_findings" "$prev" --all 2>/dev/null || true)
    must_ids=" "
    while IFS=$'\t' read -r mid _rest; do
      [[ -n "$mid" ]] && must_ids+="$mid "
    done < <(bash "$list_findings" "$latest" --must-fix 2>/dev/null || true)
    carried=""
    while IFS=$'\t' read -r rid ref _rest; do
      [[ "$must_ids" == *" $rid "* ]] || continue
      if [[ "$ref" == "-" ]]; then
        echo "loop-next: warning: $rid has no 前回 line" >&2
        continue
      fi
      for one in $(printf '%s' "$ref" | grep -oE 'R-[0-9]+' || true); do
        if [[ "$prev_must" == *" $one "* ]]; then
          carried+="${carried:+, }$rid<-$one"
        fi
      done
    done < <(prev_refs "$latest")
    [[ -z "$carried" ]] || emit stop-no-progress "same must-fix remains: $carried"
  fi
  emit fix "must-fix ${must_fix}"
fi

((question == 0)) || emit stop-question "question ${question} in latest REVIEW"
if [[ "$request" == "resume" && "$round" -eq 1 ]]; then
  emit stop-not-in-loop "resume REVIEW has no must-fix; the loop was not entered"
fi
emit retro "must-fix, question, and regression are all empty"
