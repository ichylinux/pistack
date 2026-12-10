#!/usr/bin/env bash
# Pick the slugs that the 振り返り cleanup may delete.
#
#   retro-slugs.sh --status <s>[,<s>...] < <porcelain lines>
#
# stdin is the lines new-retro-file.sh --porcelain printed (the RETRO: lines a
# retro child returned), one per RETRO:
#   status=<created|appended|skipped> TAB slug=<slug> TAB path=<path> [TAB ...]
# Other lines are ignored. For each line whose status is in --status, the
# RETRO at path must exist as a regular file and its front matter slug must
# equal the slug field; then that slug is printed, once, in input order.
# A line that fails the check is reported on stderr and its slug is not
# printed. Exit 0 when at least one slug is printed, 1 when none, 2 on a usage
# error.
set -euo pipefail

usage() {
  echo "usage: retro-slugs.sh --status <s>[,<s>...] < <new-retro-file.sh --porcelain lines>" >&2
}

statuses=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --status)
      [[ $# -ge 2 && -n "$2" ]] || { usage; exit 2; }
      statuses="$2"
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
[[ -n "$statuses" ]] || { usage; exit 2; }

fm_slug() {
  awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    in_fm && /^---\r?$/ { exit }
    in_fm && /^slug:/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^slug:[ \t]*/, "", line)
      sub(/[ \t]+$/, "", line)
      if (line ~ /^".*"$/) { line = substr(line, 2, length(line) - 2); gsub(/\\"/, "\"", line) }
      print line
      exit
    }
  ' "$1"
}

printed=""
count=0
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  # 子の要約の行頭（例: "RETRO: "）は外す
  line="${line#*status=}"
  [[ "$line" != "" ]] || continue
  st="" slug="" path=""
  IFS=$'\t' read -r -a fields <<<"status=$line"
  for f in "${fields[@]}"; do
    case "$f" in
      status=*) st="${f#status=}" ;;
      slug=*) slug="${f#slug=}" ;;
      path=*) path="${f#path=}" ;;
    esac
  done
  [[ -n "$st" && -n "$slug" && -n "$path" ]] || continue
  case ",$statuses," in
    *",$st,"*) ;;
    *) continue ;;
  esac
  if [[ -L "$path" || ! -f "$path" ]]; then
    echo "retro-slugs: missing RETRO: $path" >&2
    continue
  fi
  got="$(fm_slug "$path")"
  if [[ "$got" != "$slug" ]]; then
    echo "retro-slugs: slug mismatch: $path (${got:-none} != $slug)" >&2
    continue
  fi
  if printf '%s' "$printed" | grep -qxF -- "$slug"; then
    continue
  fi
  printed="$printed$slug"$'\n'
  printf '%s\n' "$slug"
  count=$((count + 1))
done

((count > 0)) || exit 1
