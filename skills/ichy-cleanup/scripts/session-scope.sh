#!/usr/bin/env bash
# Split the uncommitted paths into those that belong to one session and the rest.
#
#   session-scope.sh --slug <slug> [dir]
#
# dir is the sessions directory (default <cwd>/.pistack/sessions; .pistack,
# .pistack/, and ./.pistack mean the same). The paths are those of
# git status --porcelain=v1 -uall in the work tree that holds dir (both sides
# of a rename), relative to its top. A path is in when it is a SPEC, REVIEW, or
# ASK file of the slug in dir, or when a SPEC or REVIEW of the slug cites it
# (a `- 場所:` line; in an 実装メモ section, a path of an item whose label
# starts with 変更ファイル or 触ったファイル or of an unlabeled line, but not of
# other labeled items such as `- 検証コマンドと結果（注記）:`, `- 残課題:`, or
# `- 003 R-001:`; in a 対応ログ section, a path of an item whose label starts
# with 触ったファイル only, not of prose that mentions the word; a label runs
# from after `- ` to the first `:` or `：`, may hold spaces and notes, and has
# no backquote, `/`, or `.`; an item is the text after its label and the lines
# below it up to the next non-blank line indented no deeper than it;
# backquotes and Japanese punctuation around a path are separators; a cite
# ending in / covers the paths under it), or when it is the session claim file
# <parent of dir>/claims/<slug>.claim. Every other path is out, including other
# sessions' files and claims.
# stdout: one line per path, "in" TAB <path> or "out" TAB <path>, in git order.
# Nothing is printed outside a work tree or when nothing is uncommitted.
# Exit 1 when dir is missing, 2 on a usage error.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/session-scope-lib.sh"

usage() {
  echo "usage: session-scope.sh --slug <slug> [dir]" >&2
}

slug=""
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 && -n "$2" ]] || { usage; exit 2; }
      slug="$2"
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
[[ -n "$slug" ]] || { usage; exit 2; }

dir="${dir%/}"
case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac
if [[ ! -d "$dir" ]]; then
  echo "session-scope: not found: $dir" >&2
  exit 1
fi

load_porcelain "$dir"
((${#PORC[@]} > 0)) || exit 0

claim_rel=""
if [[ "$PISTACK_REL" == */* ]]; then
  claim_rel="${PISTACK_REL%/*}/claims/${slug}.claim"
elif [[ -n "$PISTACK_REL" && "$PISTACK_REL" != "." ]]; then
  claim_rel="claims/${slug}.claim"
fi

cites=()
shopt -s nullglob
for f in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md; do
  base="${f##*/}"
  [[ "$base" =~ $session_file_re ]] || continue
  [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
  while IFS=$'\t' read -r mode cite; do
    [[ -n "$cite" ]] || continue
    cites+=("$mode"$'\t'"$cite")
  done < <(file_cite_list "$f")
done
shopt -u nullglob

for p in "${PORC[@]}"; do
  where="out"
  if session_file_hit "$p" "$slug"; then
    where="in"
  elif [[ -n "$claim_rel" && "$p" == "$claim_rel" ]]; then
    where="in"
  else
    for c in "${cites[@]+"${cites[@]}"}"; do
      if cite_hits "${c%%$'\t'*}" "${c#*$'\t'}" "$p"; then
        where="in"
        break
      fi
    done
  fi
  printf '%s\t%s\n' "$where" "$p"
done
