#!/usr/bin/env bash
# Mark a review report as finished. ichy-review runs it once, as the last step.
#
#   finish-review.sh <report.md>
#
# Runs list-findings.sh --sync-frontmatter (severity counts and status), then
# sets "written: yes" in the front matter, adding the line when it is missing.
# Until then the report is unfinished (is_review_unfinished in
# session-classify.sh), even when it already has findings. ichy-fix must not
# run this: a fix does not finish a review.
# stdout is the line of --sync-frontmatter. Exit 1 when the report is missing,
# is a symlink, or has no closed front matter with a status line (written is
# not changed), 2 on a usage error.
set -euo pipefail

if [[ $# -ne 1 || "$1" == -* || -z "$1" ]]; then
  echo "usage: finish-review.sh <report.md>" >&2
  exit 2
fi
report="$1"
if [[ ! -f "$report" ]]; then
  echo "finish-review: not found: $report" >&2
  exit 1
fi

line="$(bash "${BASH_SOURCE[0]%/*}/../../ichy-fix/scripts/list-findings.sh" "$report" --sync-frontmatter)" || exit 1

tmp="$report.ichy-tmp.$$"
if ! awk '
  NR == 1 && /^---\r?$/ { in_fm = 1; print; next }
  in_fm && /^---\r?$/ {
    if (!done) print "written: yes"
    in_fm = 0; closed = 1; print; next
  }
  in_fm && /^written:/ { if (!done) print "written: yes"; done = 1; next }
  { print }
  END { exit(closed ? 0 : 1) }
' "$report" >"$tmp"; then
  rm -f "$tmp"
  echo "finish-review: the front matter is not closed: $report" >&2
  exit 1
fi
cat "$tmp" >"$report"
rm -f "$tmp"
printf '%s\n' "$line"
