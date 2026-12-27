#!/usr/bin/env bash
# Decide whether one REVIEW lets the review/fix loop exit.
#
#   review-state.sh <report.md>
#
# stdout is one line of tab-separated fields:
#   state=<resolved|must-fix|question|regression|unclosed|unfinished>  must_fix=<n>  question=<n>  regression=<n>
# The counts come from list-findings.sh --must-fix, --question, and
# --regression. state is the first that applies, in this order:
#   unfinished  the report is not written yet (is_review_unfinished): the front
#               matter has a written line that is not yes, whatever findings
#               are there so far; or, in a report without a written line,
#               status open, no findings, and a placeholder of the template is
#               left. A report with a newer REVIEW of the same slug is not
#               unfinished. The counts can be above 0
#   unclosed    an HTML comment or code fence is left open (counts are unsafe)
#   regression  at least one finding is in state regression
#   question    at least one finding is in state question
#   must-fix    at least one open finding whose severity is not low or info
#   resolved    none of the above; a written report with no findings is resolved
# Only resolved lets the loop exit to retro and cleanup.
# Exit 0 whenever the line is printed, 1 when the report is missing, 2 on a
# usage error.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/session-classify.sh"
LF="${BASH_SOURCE[0]%/*}/../../ichy-fix/scripts/list-findings.sh"

if [[ $# -ne 1 || "$1" == -* ]]; then
  echo "usage: review-state.sh <report.md>" >&2
  exit 2
fi
report="$1"
if [[ ! -f "$report" ]]; then
  echo "review-state: not found: $report" >&2
  exit 1
fi

count_rows() { # <mode>
  local out ec
  set +e
  out="$(bash "$LF" "$report" "$1" 2>/dev/null)"
  ec=$?
  set -e
  case "$ec" in
    0) ;;
    3) printf '0\n'; return 0 ;;
    *)
      echo "review-state: list-findings $1 failed: $report" >&2
      exit 1
      ;;
  esac
  if [[ -z "$out" ]]; then
    printf '0\n'
  else
    printf '%s\n' "$out" | wc -l | tr -d ' '
  fi
}

must_fix="$(count_rows --must-fix)"
question="$(count_rows --question)"
regression="$(count_rows --regression)"
read -r _total _open unclosed _blocking <<<"$(findings_summary "$report")"

if is_review_unfinished "$report"; then
  state="unfinished"
elif [[ "${unclosed:-0}" != "0" ]]; then
  state="unclosed"
elif ((regression > 0)); then
  state="regression"
elif ((question > 0)); then
  state="question"
elif ((must_fix > 0)); then
  state="must-fix"
else
  state="resolved"
fi

printf 'state=%s\tmust_fix=%s\tquestion=%s\tregression=%s\n' "$state" "$must_fix" "$question" "$regression"
