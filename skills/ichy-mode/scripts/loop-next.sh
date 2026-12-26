#!/usr/bin/env bash
# Decide the next step of the review/fix loop after a review.
#
#   loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once>
#                --start <REVIEW> --latest <REVIEW> [--prev <REVIEW>]
#
# --start is the REVIEW the loop began with: the first review of this request,
# or the review-open file of a resume. --latest is the newest REVIEW of the
# same slug (latest-session-file.sh). Both must be
# <YYYY-MM-DD>-<slug>-<NNN>-REVIEW.md files of the same slug in one directory.
# --prev defaults to the REVIEW of that slug with the largest NNN below
# --latest and not below --start.
#
# round is the number of REVIEW files of the slug from --start to --latest
# (NNN range, superseded included). Round 1 is the first review. A fix is
# allowed after rounds 1 to 3; after round 4 the loop stops (at most 3 fixes).
# A REVIEW below --latest whose only recorded fix is the regression re-fix
# (regression_refix without fix_model, see fix-record.sh) is not counted, so
# that one extra fix takes nothing from the 3. With both keys a normal fix ran
# after the re-fix, and the REVIEW is counted like any other.
#
# The regression re-fix is allowed once per loop: its record is looked up in
# the REVIEW files from --start to --latest. With --request resume the files do
# not tell whether --start continues an earlier loop, so every REVIEW of the
# slug up to --latest counts, before --start too.
#
# A finding of --latest carries a finding of --prev when its block has a line
# "- 前回: R-###" naming that ID. The previous must-fix set is every finding of
# --prev whose severity is not low or info and whose state is not regression
# (its state when it was reviewed was open; fix may have closed it since).
# When the re-fix is the only recorded fix of --prev, the counts are not
# compared (its findings were regressions, not a must-fix count to shrink
# from); a carried finding still stops the loop. When a normal fix ran after
# the re-fix, the counts are compared without the findings of --prev that have
# a line "- 分類: 回帰": the re-fix closed them, not the normal fix.
#
# stdout is one line of tab-separated fields: next=<...>  round=<n>  reason=<text>
#   next=fix               run fix with --latest
#   next=retro             the loop is over; run retro with --latest
#   next=refix-regression  a finding is in state regression and the one re-fix
#                          of this loop is unused; the caller judges whether
#                          to run it
#   next=stop-regression   a finding is in state regression and the re-fix was
#                          used (arena rules apply)
#   next=stop-question     a finding is in state question
#   next=stop-unclosed     a comment or code fence in --latest is left open
#   next=stop-unfinished   --latest is not written yet (review-state.sh unfinished)
#   next=stop-no-progress  must-fix did not shrink, or a carried finding is still must-fix
#   next=stop-max-rounds   round 4 or later still has must-fix
#   next=stop-not-in-loop  fix-once, or a resume whose first review has no must-fix
# Exit 0 whenever the line is printed, 1 when a file is missing, 2 on a usage
# error.
set -euo pipefail

HERE="${BASH_SOURCE[0]%/*}"
source "$HERE/../../ichy-cleanup/scripts/session-classify.sh"
RS="$HERE/../../ichy-cleanup/scripts/review-state.sh"
LF="$HERE/../../ichy-fix/scripts/list-findings.sh"
FR="$HERE/fix-record.sh"
MAX_FIX_ROUNDS=3

usage() {
  cat >&2 <<'USAGE'
usage: loop-next.sh --request <implement|review-fix|session-complete|resume|fix-once>
                    --start <REVIEW> --latest <REVIEW> [--prev <REVIEW>]
USAGE
}

request=""
start=""
latest=""
prev=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --request | --start | --latest | --prev)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      case "$1" in
        --request) request="$2" ;;
        --start) start="$2" ;;
        --latest) latest="$2" ;;
        --prev) prev="$2" ;;
      esac
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done

case "$request" in
  implement | review-fix | session-complete | resume | fix-once) ;;
  *) usage; exit 2 ;;
esac
[[ -n "$start" && -n "$latest" ]] || { usage; exit 2; }
for f in "$start" "$latest" ${prev:+"$prev"}; do
  [[ -f "$f" ]] || { echo "loop-next: not found: $f" >&2; exit 1; }
done

parse_session "$latest" && [[ "$SESSION_KIND" == "REVIEW" ]] ||
  { echo "loop-next: not a REVIEW file: $latest" >&2; exit 2; }
slug="$SESSION_SLUG"
latest_seq=$((10#$SESSION_SEQ))
parse_session "$start" && [[ "$SESSION_KIND" == "REVIEW" && "$SESSION_SLUG" == "$slug" ]] ||
  { echo "loop-next: --start is not a REVIEW of slug $slug: $start" >&2; exit 2; }
start_seq=$((10#$SESSION_SEQ))
((start_seq <= latest_seq)) || { echo "loop-next: --start is newer than --latest" >&2; exit 2; }
dir="$(cd "$(dirname "$latest")" && pwd)"
[[ "$(cd "$(dirname "$start")" && pwd)" == "$dir" ]] ||
  { echo "loop-next: --start and --latest are in different directories" >&2; exit 2; }

refixed="$(bash "$FR" list --latest "$latest")"
refix_only="$(bash "$FR" list --latest "$latest" --refix-only)"
# このループで使った再 fix。再開では前のループの続きか分からないので、全件を見る
used="$refixed"
[[ "$request" == "resume" ]] || used="$(bash "$FR" list --latest "$latest" --start "$start")"
in_list() { # <REVIEW> <list>
  [[ -n "$2" ]] && grep -qxF -- "$dir/${1##*/}" <<<"$2"
}

# 各指摘の「- <label>:」行（コメントとコードフェンスの外）を <ID> TAB <値> で出す
block_lines() { # <REVIEW> <label>
  awk -v label="$2" '
    BEGIN { region = "normal"; id = ""; re = "^[ \t]*- " label ":" }
    {
      sub(/\r$/, "")
      if (region == "comment") { if ($0 ~ /-->/) region = "normal"; next }
      if (region == "fence") { if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = "normal"; next }
      if ($0 ~ /<!--/) { region = "comment"; if ($0 ~ /-->/) region = "normal"; next }
      if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) { region = "fence"; next }
      if ($0 ~ /^### R-[0-9]+ \[/) { id = $0; sub(/^### /, "", id); sub(/[ \t].*/, "", id); next }
      if ($0 ~ /^## /) { id = ""; next }
      if (id != "" && $0 ~ re) { v = $0; sub(re, "", v); print id "\t" v }
    }
  ' "$1"
}

round=0
auto_prev=""
auto_prev_seq=-1
shopt -s nullglob
for f in "$dir"/*-REVIEW.md; do
  parse_session "$f" || continue
  [[ "$SESSION_SLUG" == "$slug" ]] || continue
  n=$((10#$SESSION_SEQ))
  ((n >= start_seq && n <= latest_seq)) || continue
  # 回帰の再 fix だけをした REVIEW は最大3周に数えない
  if ((n == latest_seq)) || ! in_list "$f" "$refix_only"; then
    round=$((round + 1))
  fi
  if ((n < latest_seq && n > auto_prev_seq)); then
    auto_prev="$f"
    auto_prev_seq=$n
  fi
done
shopt -u nullglob
[[ -n "$prev" ]] || prev="$auto_prev"

emit() { # <next> <reason>
  printf 'next=%s\tround=%s\treason=%s\n' "$1" "$round" "$2"
  exit 0
}

if [[ "$request" == "fix-once" ]]; then
  emit stop-not-in-loop "fix-once runs fix once and does not loop"
fi

state_line="$(bash "$RS" "$latest")"
state="${state_line%%$'\t'*}"
state="${state#state=}"
must_fix="$(printf '%s\n' "$state_line" | tr '\t' '\n' | sed -n 's/^must_fix=//p')"

case "$state" in
  unclosed) emit stop-unclosed "an HTML comment or code fence is left open in the latest REVIEW" ;;
  unfinished) emit stop-unfinished "the latest REVIEW is not finished (no findings and template placeholders left)" ;;
  regression)
    if [[ -n "$used" ]]; then
      emit stop-regression "the latest REVIEW has a regression finding and the re-fix was already used"
    fi
    emit refix-regression "the latest REVIEW has a regression finding and the re-fix is unused"
    ;;
  question) emit stop-question "the latest REVIEW has a question finding" ;;
  resolved)
    if [[ "$request" == "resume" && "$start_seq" -eq "$latest_seq" ]]; then
      emit stop-not-in-loop "the resumed REVIEW has no must-fix, so the loop is not entered"
    fi
    emit retro "must-fix, question, and regression are empty"
    ;;
esac

if ((round > MAX_FIX_ROUNDS)); then
  emit stop-max-rounds "must-fix remains after $MAX_FIX_ROUNDS fix rounds"
fi

if [[ -n "$prev" ]]; then
  # 前の周の must-fix の集合（重要度が low / info 以外で、regression でないもの）
  prev_ids="$(
    { bash "$LF" "$prev" --all 2>/dev/null || true; } |
      awk -F'\t' '{ s = tolower($2); if (s != "low" && s != "info" && $3 != "regression") print $1 }'
  )"
  prev_n=0
  [[ -z "$prev_ids" ]] || prev_n="$(printf '%s\n' "$prev_ids" | wc -l | tr -d ' ')"
  latest_must="$({ bash "$LF" "$latest" --must-fix 2>/dev/null || true; } | cut -f1)"
  # 今の周の指摘 ID と、「- 前回:」行が挙げる前の周の ID の組
  carried="$(
    block_lines "$latest" 前回 | awk -F'\t' '
      {
        v = $2
        while (match(v, /R-[0-9]+/)) {
          print $1 "\t" substr(v, RSTART, RLENGTH)
          v = substr(v, RSTART + RLENGTH)
        }
      }
    '
  )"
  kept=""
  if [[ -n "$carried" && -n "$latest_must" && -n "$prev_ids" ]]; then
    while IFS=$'\t' read -r now was; do
      grep -qxF "$now" <<<"$latest_must" || continue
      grep -qxF "$was" <<<"$prev_ids" || continue
      kept="${kept:+$kept,}$now<-$was"
    done <<<"$carried"
  fi
  if [[ -n "$kept" ]]; then
    emit stop-no-progress "the same finding is still must-fix: $kept"
  fi
  if in_list "$prev" "$refixed" && [[ -n "$prev_ids" ]]; then
    # 再 fix が直した回帰は、そのあとの通常の fix が減らした数に入れない
    regressions="$(block_lines "$prev" 分類 | awk -F'\t' '$2 ~ /^[ \t]*回帰/ { print $1 }')"
    if [[ -n "$regressions" ]]; then
      prev_n="$(grep -cvxF -- "$regressions" <<<"$prev_ids" || true)"
    fi
  fi
  if ! in_list "$prev" "$refix_only" && ((must_fix >= prev_n)); then
    emit stop-no-progress "must-fix did not shrink: $prev_n -> $must_fix"
  fi
fi

emit fix "must-fix remains in round $round"
