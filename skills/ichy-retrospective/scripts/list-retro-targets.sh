#!/usr/bin/env bash
# List the sessions ichy-retrospective distills by default: the sessions
# ichy-cleanup would DELETE, plus the ASK records that share their slug.
#
#   list-retro-targets.sh [dir|report.md|spec.md]
#
# stdout is TSV, one row per file:
#   TARGET  <slug>  <session file>   (the lowest NNN SPEC or REVIEW of a finished
#                                     session; its date is the session start date)
#   ASK     <slug>  <ask file>       (same slug as a TARGET row; an ASK does not
#                                     set the start date or become the TARGET)
# A session with a must-fix or question still open, a SPEC-only session, and a
# session with a newer unreviewed SPEC never appear. Open low and info findings
# do not keep a session out. The deletion rule lives in
# cleanup-reviews.sh; this script runs its dry run and reads the DELETE lines
# instead of re-implementing the decision. A KEEP whose only reason is
# "tracked by git" is finished too: tracking blocks deletion, not distillation.
# No argument, and .pistack / .pistack/ / ./.pistack, mean <cwd>/.pistack/sessions.
# The directory is not created.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cleanup="$script_dir/../../ichy-cleanup/scripts/cleanup-reviews.sh"
[[ -f "$cleanup" ]] || {
  echo "list-retro-targets: missing $cleanup" >&2
  exit 3
}

case "$#" in
  0) cleanup_out="$(bash "$cleanup")" ;;
  1) cleanup_out="$(bash "$cleanup" "$1")" ;;
  *)
    echo "usage: $(basename "$0") [dir|report.md|spec.md]" >&2
    exit 2
    ;;
esac

dir=""
slugs=""
while IFS= read -r line; do
  case "$line" in
    '# dir: '*)
      dir="${line#\# dir: }"
      dir="${dir% (dry-run)}"
      dir="${dir% (apply)}"
      ;;
    'DELETE ['*)
      base="${line##*/}"
      [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]] || continue
      slugs="$slugs${BASH_REMATCH[1]}"$'\n'
      ;;
    *'<- tracked by git; pass --allow-tracked to delete')
      base="${line##*/}"
      base="${base%%  <-*}"
      [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]] || continue
      slugs="$slugs${BASH_REMATCH[1]}"$'\n'
      ;;
  esac
done <<<"$cleanup_out"

[[ -n "$dir" ]] || exit 0
[[ -d "$dir" ]] || {
  echo "list-retro-targets: not a directory: $dir" >&2
  exit 1
}
dir="$(cd "$dir" && pwd)"

slug_list="$(printf '%s' "$slugs" | sed '/^$/d' | sort -u)"
[[ -n "$slug_list" ]] || exit 0

shopt -s nullglob
while IFS= read -r slug; do
  [[ -n "$slug" ]] || continue
  session=""
  session_seq=""
  session_date=""
  for f in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md; do
    base="${f##*/}"
    [[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW)\.md$ ]] || continue
    [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
    n=$((10#${BASH_REMATCH[3]}))
    if [[ -z "$session" ]] || ((n < session_seq)) ||
      { ((n == session_seq)) && [[ "${BASH_REMATCH[1]}" < "$session_date" ]]; }; then
      session="$f"
      session_seq="$n"
      session_date="${BASH_REMATCH[1]}"
    fi
  done
  [[ -n "$session" ]] || continue
  printf 'TARGET\t%s\t%s\n' "$slug" "$session"
  for a in "$dir"/*-ASK.md; do
    base="${a##*/}"
    [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-ASK\.md$ ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
    printf 'ASK\t%s\t%s\n' "$slug" "$a"
  done
done <<<"$slug_list"
shopt -u nullglob
