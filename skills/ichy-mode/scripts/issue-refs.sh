#!/usr/bin/env bash
# Handle the GitHub issue numbers a request names, from the check to the
# "(refs #65)" at the end of a commit subject.
#
#   issue-refs.sh check <n> [<n> ...]
#   issue-refs.sh record (--slug <slug> | --title "<title>") (--none | <n> [<n> ...])
#   issue-refs.sh show --slug <slug>
#   issue-refs.sh subject --subject "<subject>" [<n> ...]
#
# <n> is 65 or #65. Repeated numbers count once; the order is kept.
#
# check asks gh, read-only, in the current directory. stdout is one line per
# number:
#   #<n> TAB found
#   #<n> TAB not-found TAB <reason>    GitHub answered that no issue has the
#                                      number, or it is a pull request
#   #<n> TAB unverified TAB <reason>   gh is missing, not logged in, offline,
#                                      too slow (ICHY_GH_TIMEOUT seconds,
#                                      default 15), not in a GitHub repository,
#                                      or failed in any other way
# Exit 1 when a number is not-found, else 0.
#
# record keeps the numbers in the ASK of the session (the one find-ask.sh gives
# for in-progress, ready, or done) as one line of its 前提 section, whatever its
# status is. The line replaces an earlier one; --none removes it. stdout is the
# ASK path. Exit 1 when there is no such ASK or no 前提 section.
#
# show prints the recorded numbers, one #<n> per line. Nothing is printed when
# there is no ASK or no line. Exit 1 when the line cannot be read.
#
# subject prints the subject with " (refs #65)" or " (refs #65, #66)" at the end
# of its first line. It is unchanged without numbers or when it already ends so.
#
# Exit 2 on a usage error, including a value that is not an issue number.
# Run check, record, and show from the project root.
set -euo pipefail

here="${BASH_SOURCE[0]%/*}"
label='- refs を付ける Issue:'

usage() {
  cat >&2 <<'USAGE'
usage: issue-refs.sh check <n> [<n> ...]
       issue-refs.sh record (--slug <slug> | --title "<title>") (--none | <n> [<n> ...])
       issue-refs.sh show --slug <slug>
       issue-refs.sh subject --subject "<subject>" [<n> ...]
USAGE
  exit 2
}

numbers=()
add_number() {
  local n="${1#\#}" seen
  if [[ ! "$n" =~ ^[1-9][0-9]{0,9}$ ]]; then
    echo "issue-refs: not an issue number: $1" >&2
    exit 2
  fi
  for seen in "${numbers[@]+"${numbers[@]}"}"; do
    [[ "$seen" != "$n" ]] || return 0
  done
  numbers+=("$n")
}

joined() { # "#65, #66"
  local n out=""
  for n in "${numbers[@]}"; do
    out="${out:+$out, }#$n"
  done
  printf '%s' "$out"
}

one_line() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# gh_url <n>: the URL gh gives for the number. Nothing here can prompt or write.
gh_url() {
  local limit="${ICHY_GH_TIMEOUT:-15}"
  local cmd=(gh issue view "$1" --json url --jq .url)
  if command -v timeout >/dev/null 2>&1; then
    cmd=(timeout "$limit" "${cmd[@]}")
  fi
  GH_PROMPT_DISABLED=1 GH_NO_UPDATE_NOTIFIER=1 "${cmd[@]}" </dev/null 2>&1
}

cmd_check() {
  local n out rc missing=0
  local none_re='[Cc]ould not resolve to an? ([Ii]ssue|[Ii]ssue or [Pp]ull [Rr]equest) with the number of '
  [[ $# -gt 0 ]] || usage
  for n in "$@"; do add_number "$n"; done
  for n in "${numbers[@]}"; do
    if ! command -v gh >/dev/null 2>&1; then
      printf '#%s\tunverified\tgh not found\n' "$n"
      continue
    fi
    rc=0
    out="$(gh_url "$n")" || rc=$?
    out="$(one_line "$out")"
    if [[ "$rc" -eq 0 && "$out" =~ /issues/[0-9]+ ]]; then
      printf '#%s\tfound\n' "$n"
    elif [[ "$rc" -eq 0 && "$out" =~ /pull/[0-9]+ ]]; then
      printf '#%s\tnot-found\tpull-request\n' "$n"
      missing=1
    elif [[ "$rc" -ne 0 && "$out" =~ $none_re ]]; then
      printf '#%s\tnot-found\tno such issue\n' "$n"
      missing=1
    elif [[ "$rc" -eq 4 ]]; then
      printf '#%s\tunverified\tgh not logged in\n' "$n"
    elif [[ "$rc" -eq 124 ]] || [[ "$rc" -eq 143 ]]; then
      printf '#%s\tunverified\tgh timed out\n' "$n"
    else
      printf '#%s\tunverified\t%s\n' "$n" "${out:-gh exit $rc}"
    fi
  done
  return "$missing"
}

# find_ask (--slug <slug> | --title <title>): the path, or exit 1 when none
find_ask() {
  local row
  row="$(bash "$here/../../ichy-ask/scripts/find-ask.sh" "$1" "$2" \
    --status in-progress,ready,done 2>/dev/null)" || return $?
  printf '%s\n' "${row##*$'\t'}"
}

cmd_record() {
  local by="" key="" none=0 ask line=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --slug | --title)
        [[ $# -ge 2 && -n "$2" && -z "$by" ]] || usage
        by="$1"
        key="$2"
        shift 2
        ;;
      --none) none=1; shift ;;
      *) add_number "$1"; shift ;;
    esac
  done
  [[ -n "$by" ]] || usage
  if [[ "$none" -eq 1 ]]; then
    ((${#numbers[@]} == 0)) || usage
  else
    ((${#numbers[@]} > 0)) || usage
    line="$label $(joined)"
  fi
  if ! ask="$(find_ask "$by" "$key")"; then
    echo "issue-refs: no ASK for $key" >&2
    exit 1
  fi
  if [[ -L "$ask" ]]; then
    echo "issue-refs: refusing symlink: $ask" >&2
    exit 1
  fi
  if ! grep -qxF -- '## 前提' "$ask"; then
    echo "issue-refs: missing section: ## 前提: $ask" >&2
    exit 1
  fi
  tmp_ask="$(mktemp "${ask%/*}/.ask-issue.XXXXXX")" # not local: the EXIT trap reads it
  trap 'rm -f "$tmp_ask"' EXIT
  # The new line goes right after the heading and its blank lines.
  LINE="$line" LABEL="$label" awk '
    function put() { if (pending && ENVIRON["LINE"] != "") print ENVIRON["LINE"]; pending = 0 }
    pending && $0 != "" { put() }
    /^## / { in_sec = 0 }
    in_sec && index($0, ENVIRON["LABEL"]) == 1 { next }
    { print }
    $0 == "## 前提" && !done { in_sec = 1; pending = 1; done = 1 }
    END { put() }
  ' "$ask" >"$tmp_ask"
  mv "$tmp_ask" "$ask"
  chmod 600 "$ask"
  printf '%s\n' "$ask"
}

cmd_show() {
  local ask line rest n rc=0
  [[ $# -eq 2 && "$1" == --slug && -n "$2" ]] || usage
  ask="$(find_ask --slug "$2")" || rc=$?
  [[ "$rc" -ne 1 ]] || return 0
  [[ "$rc" -eq 0 ]] || exit "$rc"
  line="$(LABEL="$label" awk '
    /^## / { in_sec = ($0 == "## 前提") }
    in_sec && index($0, ENVIRON["LABEL"]) == 1 { sub(/\r$/, ""); print; exit }
  ' "$ask")"
  [[ -n "$line" ]] || return 0
  rest="${line#"$label"}"
  rest="${rest# }"
  if [[ ! "$rest" =~ ^#[1-9][0-9]{0,9}(,\ #[1-9][0-9]{0,9})*$ ]]; then
    echo "issue-refs: cannot read the issue line: $ask" >&2
    exit 1
  fi
  for n in ${rest//,/ }; do add_number "$n"; done
  printf '#%s\n' "${numbers[@]}"
}

cmd_subject() {
  local subject="" first suffix
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --subject)
        [[ $# -ge 2 && -n "$2" ]] || usage
        subject="$2"
        shift 2
        ;;
      *) add_number "$1"; shift ;;
    esac
  done
  [[ -n "$subject" ]] || usage
  if ((${#numbers[@]} > 0)); then
    first="${subject%%$'\n'*}"
    suffix=" (refs $(joined))"
    [[ "$first" == *"$suffix" ]] || subject="$first$suffix${subject#"$first"}"
  fi
  printf '%s\n' "$subject"
}

[[ $# -gt 0 ]] || usage
mode="$1"
shift
case "$mode" in
  check) cmd_check "$@" ;;
  record) cmd_record "$@" ;;
  show) cmd_show "$@" ;;
  subject) cmd_subject "$@" ;;
  *) usage ;;
esac
