#!/usr/bin/env bash
# Split the uncommitted paths into those one session cites and the rest.
#
#   session-scope.sh --slug <slug> [dir]
#
# stdout: one line per path of `git status --porcelain -uall` (both sides of a
# rename), relative to the repository top:
#   in TAB <path>    a session file of the slug, or a path a SPEC / REVIEW of the
#                    slug cites (`- 場所:` or the 実装メモ section)
#   out TAB <path>   anything else (not this session's scope)
# The rule is the one pick-resume-session.sh uses for dirty / clean.
# No output when there is no change, no git, or dir is outside the work tree.
# No argument dir, .pistack, .pistack/, or ./.pistack means <cwd>/.pistack/sessions.
# Exit: 0 printed / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") --slug <slug> [dir]" >&2
  exit 2
}

slug=""
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 && -n "$2" ]] || usage
      slug="$2"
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
[[ -n "$slug" ]] || usage
case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac

source "${BASH_SOURCE[0]%/*}/pick-resume-session.sh"

load_porcelain "$dir"
((${#PORC[@]} > 0)) || exit 0

cite_files=()
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  base="${f##*/}"
  [[ "$base" =~ $session_file_re ]] || continue
  [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
  cite_files+=("$f")
done
shopt -u nullglob

all=("${PORC[@]}")
for path in "${all[@]}"; do
  where="out"
  if session_file_hit "$path" "$slug"; then
    where="in"
  else
    PORC=("$path")
    for f in ${cite_files[@]+"${cite_files[@]}"}; do
      if file_cites "$f"; then
        where="in"
        break
      fi
    done
  fi
  printf '%s\t%s\n' "$where" "$path"
done
