#!/usr/bin/env bash
# Replace only the effort suffix of a model slug. This does not judge difficulty.
#
#   effort-slug.sh --slug <slug> --effort <level>
#   effort-slug.sh --show --slug <slug>
#
# stdout is one line: the rewritten slug, or with --show the current effort
# token. The same effort prints the original slug and exits 0.
# Exit 2 prints no slug. That is a missing effort suffix, a level outside
# off / none / minimal / low / medium / high / xhigh / max, or bad arguments.
# A trailing -fast is kept. The effort token is the hyphen-token just before
# fast, or the last hyphen-token when the slug does not end in -fast.
set -euo pipefail

LEVELS="off none minimal low medium high xhigh max"

die() {
  printf 'effort-slug: %s\n' "$*" >&2
  exit 2
}

is_level() {
  local word
  # LEVELS is a fixed single-space list. Compare the whole argument to one word.
  for word in $LEVELS; do
    if [[ -z "${word-}" ]]; then
      continue
    fi
    if [[ "$1" == "$word" ]]; then
      return 0
    fi
  done
  return 1
}

# Print the effort token. A trailing -fast is not the token.
effort_of() {
  local slug="$1" body token
  body="$slug"
  if [[ "$body" == *-fast ]]; then
    body="${body%-fast}"
  fi
  [[ -n "$body" ]] || return 1
  token="${body##*-}"
  is_level "$token" || return 1
  printf '%s\n' "$token"
}

# Print the rewritten slug. Return 1 when the slug has no effort token.
rewrite() {
  local slug="$1" level="$2" token stem fast_suffix replaced
  token="$(effort_of "$slug")" || return 1
  if [[ "$token" == "$level" ]]; then
    printf '%s\n' "$slug"
    return 0
  fi
  fast_suffix=""
  stem="$slug"
  if [[ "$slug" == *-fast ]]; then
    fast_suffix="-fast"
    stem="${slug%-fast}"
  fi
  replaced="${stem%"$token"}${level}${fast_suffix}"
  printf '%s\n' "$replaced"
}

show=0
have_slug=0
have_effort=0
slug=""
effort=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --slug)
      [[ $# -ge 2 ]] || die "--slug needs a value"
      [[ "$have_slug" -eq 0 ]] || die "duplicate --slug"
      slug="$2"
      have_slug=1
      shift 2
      ;;
    --effort)
      [[ $# -ge 2 ]] || die "--effort needs a value"
      [[ "$have_effort" -eq 0 ]] || die "duplicate --effort"
      effort="$2"
      have_effort=1
      shift 2
      ;;
    --show)
      [[ "$show" -eq 0 ]] || die "duplicate --show"
      show=1
      shift
      ;;
    *)
      die "unknown argument"
      ;;
  esac
done

[[ "$have_slug" -eq 1 ]] || die "--slug is required"
case "$slug" in
  *$'\n'* | *$'\r'*) die "invalid slug" ;;
esac

if [[ "$show" -eq 1 ]]; then
  [[ "$have_effort" -eq 0 ]] || die "--show does not take --effort"
  token="$(effort_of "$slug")" || die "no effort suffix"
  printf '%s\n' "$token"
  exit 0
fi

[[ "$have_effort" -eq 1 ]] || die "--effort is required"
case "$effort" in
  *$'\n'* | *$'\r'*) die "invalid effort" ;;
esac
is_level "$effort" || die "invalid effort"
rewrite "$slug" "$effort" || die "no effort suffix"
