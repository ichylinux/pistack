#!/usr/bin/env bash
# Build the numbered list ichy-mode shows when no request was given, and
# resolve the user's answer to one entry of it.
#
#   request-menu.sh build [dir]
#   request-menu.sh resolve --answer "<answer>" [dir]
#
# build runs pick-resume-session.sh, list-in-progress-asks.sh, and
# list-retro-targets.sh and does not re-implement their decisions.
# stdout of build:
#   state=<no open session|resume|choose|busy>
#   <n> TAB <kind> TAB <label> TAB <slug> TAB <absolute path>   (one per entry)
#   prompt=free-text                                            (only with no entry)
# kind is ask | resume | implement | spec-only | session | other-request | wait | retro.
# ASK rows come first, then the rows of the state, then retro when
# list-retro-targets.sh prints at least one TARGET. slug and path are "-"
# when the entry has none. Numbers start at 1 and are final: show them as is.
#
# resolve builds the same list again and prints
#   kind=<kind|free-text> TAB slug=<slug|-> TAB path=<path|->
# A number selects that entry. A number that is not listed prints "reprompt"
# and exits 1. A free-text answer equal to 振り返り is the retro request. In
# choose, a free-text answer equal to a session row's slug or absolute path
# selects that row; ASK rows are selected by number only; any other free text
# prints "reprompt" and exits 1. In the other states, other free text is the
# user's own request (kind=free-text).
# dir is passed to the three scripts; default <cwd>/.pistack/sessions.
# Exit: 0 printed / 1 reprompt or a script failed / 2 usage
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") build [dir] | resolve --answer <answer> [dir]" >&2
  exit 2
}

[[ $# -ge 1 ]] || usage
cmd="$1"
shift
answer=""
have_answer=0
dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --answer)
      [[ $# -ge 2 ]] || usage
      answer="$2"
      have_answer=1
      shift 2
      ;;
    -h | --help) usage ;;
    -*) usage ;;
    *)
      [[ -z "$dir" ]] || usage
      dir="$1"
      shift
      ;;
  esac
done
case "$cmd" in
  build) [[ "$have_answer" -eq 0 ]] || usage ;;
  resolve) [[ "$have_answer" -eq 1 ]] || usage ;;
  *) usage ;;
esac

here="${BASH_SOURCE[0]%/*}"
cleanup_dir="$here/../../ichy-cleanup/scripts"
retro_dir="$here/../../ichy-retrospective/scripts"

dir_args=()
[[ -z "$dir" ]] || dir_args=("$dir")

pick="$(bash "$cleanup_dir/pick-resume-session.sh" ${dir_args[@]+"${dir_args[@]}"})" || {
  echo "request-menu: pick-resume-session.sh failed" >&2
  exit 1
}
asks="$(bash "$cleanup_dir/list-in-progress-asks.sh" ${dir_args[@]+"${dir_args[@]}"})" || {
  echo "request-menu: list-in-progress-asks.sh failed" >&2
  exit 1
}
retro_count=0
if retro_out="$(bash "$retro_dir/list-retro-targets.sh" ${dir_args[@]+"${dir_args[@]}"} 2>/dev/null)"; then
  retro_count="$(printf '%s\n' "$retro_out" | grep -c '^TARGET' || true)"
else
  echo "request-menu: list-retro-targets.sh failed" >&2
  exit 1
fi

first="$(printf '%s\n' "$pick" | head -n 1 | cut -f1)"
case "$first" in
  "no open session" | resume | choose | busy) state="$first" ;;
  *)
    echo "request-menu: unexpected pick-resume-session.sh output: $first" >&2
    exit 1
    ;;
esac

kinds=()
labels=()
slugs=()
paths=()
add() {
  kinds+=("$1")
  labels+=("$2")
  slugs+=("${3:--}")
  paths+=("${4:--}")
}

ask_slug() {
  local base="${1##*/}"
  if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-ASK\.md$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  fi
}

while IFS=$'\t' read -r a_date a_title a_path; do
  [[ -n "${a_path:-}" ]] || continue
  add ask "タスクメモ「${a_title}」（${a_date}）" "$(ask_slug "$a_path")" "$a_path"
done <<<"$asks"

case "$state" in
  resume)
    IFS=$'\t' read -r _ r_state r_slug r_path <<<"$(printf '%s\n' "$pick" | head -n 1)"
    add resume "続き（${r_slug}）" "$r_slug" "$r_path"
    add implement "実装して"
    add spec-only "仕様だけ先に"
    ;;
  choose)
    while IFS=$'\t' read -r c_state c_slug c_path c_mark; do
      [[ -n "${c_path:-}" ]] || continue
      add session "${c_state} ${c_slug} ${c_mark} ${c_path}" "$c_slug" "$c_path"
    done < <(printf '%s\n' "$pick" | tail -n +2)
    ;;
  busy)
    add other-request "別の依頼を書く"
    add wait "保持中の実行が終わってから、もう一度依頼する"
    ;;
esac
if ((retro_count > 0)); then
  add retro "振り返り"
fi

if [[ "$cmd" == "build" ]]; then
  printf 'state=%s\n' "$state"
  if ((${#kinds[@]} == 0)); then
    printf 'prompt=free-text\n'
    exit 0
  fi
  for i in "${!kinds[@]}"; do
    printf '%d\t%s\t%s\t%s\t%s\n' "$((i + 1))" "${kinds[i]}" "${labels[i]}" "${slugs[i]}" "${paths[i]}"
  done
  exit 0
fi

pick_entry() {
  printf 'kind=%s\tslug=%s\tpath=%s\n' "${kinds[$1]}" "${slugs[$1]}" "${paths[$1]}"
  exit 0
}
reprompt() {
  printf 'reprompt\n'
  exit 1
}

a="$answer"
a="${a#"${a%%[![:space:]]*}"}"
a="${a%"${a##*[![:space:]]}"}"
a="${a%.}"
if [[ "$a" =~ ^[0-9]+$ ]]; then
  n=$((10#$a))
  if ((n >= 1 && n <= ${#kinds[@]})); then
    pick_entry "$((n - 1))"
  fi
  reprompt
fi
[[ -n "$a" ]] || reprompt
if [[ "$a" == "振り返り" ]]; then
  printf 'kind=retro\tslug=-\tpath=-\n'
  exit 0
fi
if [[ "$state" == "choose" ]]; then
  for i in "${!kinds[@]}"; do
    [[ "${kinds[i]}" == "session" ]] || continue
    if [[ "$a" == "${slugs[i]}" || "$a" == "${paths[i]}" ]]; then
      pick_entry "$i"
    fi
  done
  reprompt
fi
printf 'kind=free-text\tslug=-\tpath=-\n'
