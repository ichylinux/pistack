#!/usr/bin/env bash
# Print the slugs of the RETROs that new-retro-file.sh --porcelain reported
# with one of the given statuses.
#
#   retro-slugs.sh --status <status[,status...]> [<porcelain line>...]
#
# Each input is one `new-retro-file.sh --porcelain` line
# (status=<created|appended|skipped> TAB slug=<slug> TAB path=<path> ...),
# optionally prefixed by `RETRO: `. With no line arguments, lines are read from
# stdin. A line is kept when its status is listed and its path exists; the slug
# printed is the RETRO's front matter slug (not the slug field of the line).
# stdout: one slug per line, first occurrence order, no duplicates.
# Exit: 0 printed (possibly nothing) / 1 a kept RETRO has no slug / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") --status <status[,status...]> [<porcelain line>...]" >&2
  exit 2
}

statuses=""
lines=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --status)
      [[ $# -ge 2 && -n "$2" ]] || usage
      statuses="$2"
      shift 2
      ;;
    -h | --help) usage ;;
    *)
      lines+=("$1")
      shift
      ;;
  esac
done
[[ -n "$statuses" ]] || usage
if ((${#lines[@]} == 0)); then
  while IFS= read -r l || [[ -n "$l" ]]; do
    lines+=("$l")
  done
fi

fm_slug() {
  awk '
    NR == 1 && /^---\r?$/ { f = 1; next }
    f && /^---\r?$/ { exit }
    f && /^slug:/ {
      v = $0
      sub(/\r$/, "", v)
      sub(/^slug:[ \t]*/, "", v)
      gsub(/"/, "", v)
      sub(/[ \t]+$/, "", v)
      print v
      exit
    }
  ' "$1"
}

seen=$'\n'
for l in ${lines[@]+"${lines[@]}"}; do
  l="${l#RETRO: }"
  l="${l%$'\r'}"
  st=""
  path=""
  IFS=$'\t' read -r -a parts <<<"$l"
  for p in ${parts[@]+"${parts[@]}"}; do
    case "$p" in
      status=*) st="${p#status=}" ;;
      path=*) path="${p#path=}" ;;
    esac
  done
  [[ -n "$st" && -n "$path" ]] || continue
  [[ ",$statuses," == *",$st,"* ]] || continue
  [[ -f "$path" ]] || continue
  s="$(fm_slug "$path")"
  if [[ -z "$s" ]]; then
    echo "retro-slugs: no slug in $path" >&2
    exit 1
  fi
  [[ "$seen" == *$'\n'"$s"$'\n'* ]] && continue
  seen+="$s"$'\n'
  printf '%s\n' "$s"
done
