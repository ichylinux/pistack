#!/usr/bin/env bash
# Print whether one REVIEW lets the loop exit, on one line.
#
#   review-state.sh <report.md>
#
# stdout: state=<resolved|must-fix|question|regression|unclosed> TAB must_fix=<n>
#         TAB question=<n> TAB regression=<n>
# The first match wins: unclosed (an HTML comment or code fence is left open,
# so the blocks cannot be trusted), regression, must-fix (open findings whose
# severity is not low or info), question, resolved. The counts come from
# list-findings.sh --summary.
# Exit: 0 printed / 1 not found / 2 usage
set -euo pipefail

if [[ $# -ne 1 || -z "$1" ]]; then
  echo "usage: $(basename "$0") <report.md>" >&2
  exit 2
fi
report="$1"
if [[ ! -f "$report" ]]; then
  echo "review-state: not found: $report" >&2
  exit 1
fi

here="${BASH_SOURCE[0]%/*}"
source "$here/session-classify.sh"

summary="$(bash "$here/../../ichy-fix/scripts/list-findings.sh" "$report" --summary 2>/dev/null)"
field() {
  printf '%s\n' "$summary" | tr '\t' '\n' | sed -n "s/^$1=//p"
}
must_fix="$(field must_fix)"
question="$(field question)"
regression="$(field regression)"
read -r _total _open unclosed _blocking <<<"$(findings_summary "$report")"

if [[ "${unclosed:-0}" != "0" ]]; then
  state="unclosed"
elif ((regression > 0)); then
  state="regression"
elif ((must_fix > 0)); then
  state="must-fix"
elif ((question > 0)); then
  state="question"
else
  state="resolved"
fi
printf 'state=%s\tmust_fix=%s\tquestion=%s\tregression=%s\n' "$state" "$must_fix" "$question" "$regression"
