#!/usr/bin/env bash
# Print the absolute path of the newest session file of one slug.
#
#   latest-session-file.sh --slug <slug> [--kind REVIEW|SPEC|any] [--include-superseded] [dir]
#
# Newest is by NNN, then date, then SPEC before REVIEW (session-classify.sh
# is_newer). The default kind is REVIEW. Files whose front matter status is
# superseded are skipped unless --include-superseded is given. mtime is not
# used. No argument, .pistack, .pistack/, or ./.pistack means
# <cwd>/.pistack/sessions. The directory is not created.
# Exit: 0 printed / 1 none found / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") --slug <slug> [--kind REVIEW|SPEC|any] [--include-superseded] [dir]" >&2
  exit 2
}

slug=""
kind="REVIEW"
include_superseded=0
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 && -n "$2" ]] || usage
      slug="$2"
      shift 2
      ;;
    --kind)
      [[ $# -ge 2 ]] || usage
      case "$2" in REVIEW | SPEC | any) kind="$2" ;; *) usage ;; esac
      shift 2
      ;;
    --include-superseded) include_superseded=1; shift ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      [[ -z "$dir" ]] || usage
      dir="${1%/}"
      shift
      ;;
  esac
done
[[ -n "$slug" ]] || usage

case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
if [[ ! -d "$dir" ]]; then
  echo "latest-session-file: not found: $dir" >&2
  exit 1
fi
dir="$(cd "$dir" && pwd -P)"

source "${BASH_SOURCE[0]%/*}/session-classify.sh"

best=""
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  parse_session "$f" || continue
  [[ "$SESSION_SLUG" == "$slug" ]] || continue
  if [[ "$kind" != "any" && "$SESSION_KIND" != "$kind" ]]; then
    continue
  fi
  if [[ "$include_superseded" -eq 0 && "$(report_status "$f")" == "superseded" ]]; then
    continue
  fi
  if [[ -z "$best" ]] || is_newer "$f" "$best"; then
    best="$f"
  fi
done
shopt -u nullglob

if [[ -z "$best" ]]; then
  echo "latest-session-file: no file for slug: $slug" >&2
  exit 1
fi
printf '%s\n' "$best"
