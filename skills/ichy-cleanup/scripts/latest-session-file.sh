#!/usr/bin/env bash
# Print the newest SPEC or REVIEW file of one session.
#
#   latest-session-file.sh --slug <slug> [--kind REVIEW|SPEC|any] [--include-superseded] [dir]
#
# dir defaults to <cwd>/.pistack/sessions (.pistack, .pistack/, and ./.pistack
# mean the same). Only <YYYY-MM-DD>-<slug>-<NNN>-(REVIEW|SPEC).md files whose
# slug equals --slug are candidates. --kind defaults to REVIEW. Files whose
# front matter status is superseded are skipped unless --include-superseded.
# Newest is the order of session-classify.sh is_newer: NNN as a number, then
# the date, then SPEC before REVIEW. mtime is never used.
# stdout is the absolute path, one line. Exit 1 when no file matches, 2 on a
# usage error. The directory is not created.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/session-classify.sh"

usage() {
  echo "usage: latest-session-file.sh --slug <slug> [--kind REVIEW|SPEC|any] [--include-superseded] [dir]" >&2
}

slug=""
kind="REVIEW"
include_superseded=0
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      slug="$2"
      shift 2
      ;;
    --kind)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      kind="$2"
      shift 2
      ;;
    --include-superseded)
      include_superseded=1
      shift
      ;;
    -*)
      usage
      exit 2
      ;;
    *)
      [[ -z "$dir" ]] || { usage; exit 2; }
      dir="$1"
      shift
      ;;
  esac
done

[[ -n "$slug" ]] || { usage; exit 2; }
case "$kind" in
  REVIEW | SPEC | any) ;;
  *) usage; exit 2 ;;
esac

dir="${dir%/}"
case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
if [[ ! -d "$dir" ]]; then
  echo "latest-session-file: not found: $dir" >&2
  exit 1
fi
dir="$(cd "$dir" && pwd)"

best=""
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  parse_session "$f" || continue
  [[ "$SESSION_SLUG" == "$slug" ]] || continue
  [[ "$kind" == "any" || "$SESSION_KIND" == "$kind" ]] || continue
  if [[ "$include_superseded" -eq 0 && "$(report_status "$f")" == "superseded" ]]; then
    continue
  fi
  if [[ -z "$best" ]] || is_newer "$f" "$best"; then
    best="$f"
  fi
done
shopt -u nullglob

if [[ -z "$best" ]]; then
  echo "latest-session-file: no ${kind} for slug: $slug" >&2
  exit 1
fi
printf '%s\n' "$best"
