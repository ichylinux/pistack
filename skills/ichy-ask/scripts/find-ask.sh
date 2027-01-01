#!/usr/bin/env bash
# Find the ASK record of one session by slug.
#
#   find-ask.sh (--title "<title>" | --slug <slug>) --status <s>[,<s>...] [dir]
#
# --title is turned into the slug with the same rule as the file names
# (ichy-cleanup session-slug.sh), so titles that differ only in case or
# punctuation find the same ASK. Candidates are <YYYY-MM-DD>-<slug>-<NNN>-ASK.md
# files directly under dir whose slug equals it and whose front matter status
# is one of --status (for example in-progress, or done,ready).
# dir defaults to <cwd>/.pistack/sessions (.pistack, .pistack/, ./.pistack too).
# stdout is one line for the candidate with the largest NNN:
#   <status> TAB <NNN> TAB <absolute path>
# When more than one file matches, stderr gets "find-ask: <n> matches".
# Exit 1 when nothing matches or dir is missing, 2 on a usage error.
# The directory is not created.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/slug-lib.sh"

usage() {
  echo "usage: find-ask.sh (--title \"<title>\" | --slug <slug>) --status <s>[,<s>...] [dir]" >&2
}

title=""
slug=""
statuses=""
dir=""
have_title=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --title | --slug | --status)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      case "$1" in
        --title) title="$2"; have_title=1 ;;
        --slug) slug="$2" ;;
        --status) statuses="$2" ;;
      esac
      shift 2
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

if [[ "$have_title" -eq 1 && -n "$slug" ]] || [[ "$have_title" -eq 0 && -z "$slug" ]]; then
  usage
  exit 2
fi
[[ -n "$statuses" ]] || { usage; exit 2; }
if [[ "$have_title" -eq 1 ]]; then
  slug="$(claim_slug_from_title "$title")"
fi

dir="${dir%/}"
case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
if [[ ! -d "$dir" ]]; then
  echo "find-ask: not found: $dir" >&2
  exit 1
fi
dir="$(cd "$dir" && pwd)"

fm_status() {
  awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    in_fm && /^---\r?$/ { exit }
    in_fm && /^[Ss][Tt][Aa][Tt][Uu][Ss]:/ {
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
best_seq=""
best_status=""
count=0
shopt -s nullglob
for f in "$dir"/*-ASK.md; do
  base="${f##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-ASK\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq="${BASH_REMATCH[2]}"
  st="$(fm_status "$f")"
  case ",$statuses," in
    *",$st,"*) ;;
    *) continue ;;
  esac
  [[ -n "$st" ]] || continue
  count=$((count + 1))
  n=$((10#$seq))
  if ((n > best_n)); then
    best="$f"
    best_n=$n
    best_seq="$seq"
    best_status="$st"
  fi
done
shopt -u nullglob

if [[ -z "$best" ]]; then
  echo "find-ask: no ASK for slug $slug with status $statuses" >&2
  exit 1
fi
if ((count > 1)); then
  echo "find-ask: $count matches" >&2
fi
printf '%s\t%s\t%s\n' "$best_status" "$best_seq" "$best"
