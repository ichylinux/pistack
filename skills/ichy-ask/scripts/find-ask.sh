#!/usr/bin/env bash
# Find the ASK of one session by slug and status.
#
#   find-ask.sh (--title "<title>" | --slug <slug>) --status <status[,status...]> [dir]
#
# --title is turned into the slug with the same rule as the session file names
# (ichy-cleanup session-slug.sh), and the ASK is matched by the slug in its file
# name, not by the front matter title. --status is a comma-separated list such
# as in-progress or done,ready, matched against the front matter status.
# stdout: one line for the match with the largest NNN:
#   <status> TAB <NNN> TAB <absolute path>
# When more than one ASK matches, stderr gets "find-ask: <n> matches".
# No argument dir, .pistack, .pistack/, or ./.pistack means <cwd>/.pistack/sessions.
# The directory is not created.
# Exit: 0 found / 1 none / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") (--title <title> | --slug <slug>) --status <status[,status...]> [dir]" >&2
  exit 2
}

title=""
slug=""
statuses=""
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --title | --slug | --status)
      [[ $# -ge 2 && -n "$2" ]] || usage
      case "$1" in
        --title) title="$2" ;;
        --slug) slug="$2" ;;
        --status) statuses="$2" ;;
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
[[ -n "$statuses" ]] || usage
if [[ -n "$title" && -n "$slug" ]] || [[ -z "$title" && -z "$slug" ]]; then
  usage
fi
if [[ -n "$title" ]]; then
  slug="$(bash "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/session-slug.sh" "$title")"
fi

case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
if [[ ! -d "$dir" ]]; then
  echo "find-ask: not found: $dir" >&2
  exit 1
fi
dir="$(cd "$dir" && pwd -P)"

fm_status() {
  awk '
    NR == 1 && /^---\r?$/ { f = 1; next }
    f && /^---\r?$/ { exit }
    f && /^[Ss][Tt][Aa][Tt][Uu][Ss]:/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[Ss][Tt][Aa][Tt][Uu][Ss]:[ \t]*/, "", line)
      gsub(/"/, "", line)
      sub(/[ \t]+$/, "", line)
      print tolower(line)
      exit
    }
  ' "$1"
}

best=""
best_n=-1
best_status=""
best_seq=""
matches=0
shopt -s nullglob
for f in "$dir"/*-ASK.md; do
  base="${f##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-ASK\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq="${BASH_REMATCH[2]}"
  st="$(fm_status "$f")"
  [[ ",$statuses," == *",$st,"* ]] || continue
  matches=$((matches + 1))
  n=$((10#$seq))
  if ((n > best_n)) || { ((n == best_n)) && [[ "$base" > "${best##*/}" ]]; }; then
    best="$f"
    best_n="$n"
    best_status="$st"
    best_seq="$seq"
  fi
done
shopt -u nullglob

if [[ -z "$best" ]]; then
  echo "find-ask: no ASK for slug $slug with status $statuses" >&2
  exit 1
fi
if ((matches > 1)); then
  echo "find-ask: $matches matches" >&2
fi
printf '%s\t%s\t%s\n' "$best_status" "$best_seq" "$best"
