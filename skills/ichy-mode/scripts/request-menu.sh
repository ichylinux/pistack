#!/usr/bin/env bash
# Build the numbered list shown when no request is given, and resolve an answer.
#
#   request-menu.sh build   [--pick-out <file>] [--asks-out <file>] [--retro-out <file>]
#   request-menu.sh resolve --answer "<answer>" [same options]
#
# build runs pick-resume-session.sh, list-in-progress-asks.sh, and
# list-retro-targets.sh with no argument (<cwd>/.pistack/sessions) and does not
# decide anything they decide. --pick-out, --asks-out, and --retro-out read a
# saved stdout of that script instead of running it.
#
# build stdout: the first line is state=<no open session|resume|choose|busy>.
# Each next line is one numbered row:
#   <n> TAB <kind> TAB <label> TAB <slug> TAB <absolute path>
# kind is ask, resume, implement, spec-only, session, other-request, wait, or
# retro. The order: ASK rows first (newest first), then the rows of the state
# (resume: 続き / 実装して / 仕様だけ先に; choose: one session row per line;
# busy: 別の依頼を書く / 保持中の実行が終わってから、もう一度依頼する;
# no open session: none), then 振り返り when there is at least one TARGET.
# slug and path are empty when a row has none. With no row, the second line is
# prompt=free-text.
#
# resolve builds the same list and prints one line for the answer:
#   kind=<kind> TAB slug=<slug> TAB path=<path>
# A number selects that row. The exact text 振り返り is kind=retro. In the
# choose state, other text selects the session row whose slug or path equals it
# (ASK rows are chosen by number only); no match prints reprompt and exits 1.
# In the other states, other text is the user's own request:
# kind=free-text with an empty slug and path. A number with no row prints
# reprompt and exits 1. Exit 2 on a usage error, 3 when an input script fails.
set -euo pipefail

HERE="${BASH_SOURCE[0]%/*}"
CLEANUP="$HERE/../../ichy-cleanup/scripts"
RETRO="$HERE/../../ichy-retrospective/scripts"

usage() {
  cat >&2 <<'USAGE'
usage: request-menu.sh build   [--pick-out <file>] [--asks-out <file>] [--retro-out <file>]
       request-menu.sh resolve --answer "<answer>" [--pick-out <file>] [--asks-out <file>] [--retro-out <file>]
USAGE
}

[[ $# -ge 1 ]] || { usage; exit 2; }
cmd="$1"
shift
case "$cmd" in
  build | resolve) ;;
  *) usage; exit 2 ;;
esac

pick_out=""
asks_out=""
retro_out=""
answer=""
has_answer=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --pick-out | --asks-out | --retro-out | --answer)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      case "$1" in
        --pick-out) pick_out="$2" ;;
        --asks-out) asks_out="$2" ;;
        --retro-out) retro_out="$2" ;;
        --answer) answer="$2"; has_answer=1 ;;
      esac
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
if [[ "$cmd" == "resolve" && "$has_answer" -ne 1 ]]; then
  usage
  exit 2
fi
if [[ "$cmd" == "build" && "$has_answer" -eq 1 ]]; then
  usage
  exit 2
fi

read_input() { # <saved file or empty> <script>
  if [[ -n "$1" ]]; then
    cat "$1" || { echo "request-menu: cannot read $1" >&2; exit 3; }
    return 0
  fi
  bash "$2" || { echo "request-menu: ${2##*/} failed" >&2; exit 3; }
}

pick="$(read_input "$pick_out" "$CLEANUP/pick-resume-session.sh")"
asks="$(read_input "$asks_out" "$CLEANUP/list-in-progress-asks.sh")"
retro="$(read_input "$retro_out" "$RETRO/list-retro-targets.sh")"

first="${pick%%$'\n'*}"
state="${first%%$'\t'*}"
case "$state" in
  "no open session" | resume | choose | busy) ;;
  *)
    echo "request-menu: unknown pick-resume-session.sh output: $first" >&2
    exit 3
    ;;
esac

# 行の内部表現は US（\x1f）区切り。タブは空欄が詰まるので使わない。
US=$'\x1f'
rows=()
add_row() { # <kind> <label> <slug> <path>
  rows+=("$1$US$2$US$3$US$4")
}

ask_slug() {
  local base="${1##*/}"
  if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-ASK\.md$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
  fi
}

if [[ -n "$asks" ]]; then
  while IFS=$'\t' read -r a_date a_title a_path; do
    [[ -n "$a_path" ]] || continue
    add_row ask "タスクメモ「${a_title}」（${a_date}）" "$(ask_slug "$a_path")" "$a_path"
  done <<<"$asks"
fi

case "$state" in
  resume)
    IFS=$'\t' read -r _ r_state r_slug r_path <<<"$first"
    add_row resume "続き" "$r_slug" "$r_path"
    add_row implement "実装して" "" ""
    add_row spec-only "仕様だけ先に" "" ""
    ;;
  choose)
    while IFS=$'\t' read -r c_state c_slug c_path c_mark; do
      [[ -n "$c_path" ]] || continue
      add_row session "$c_state $c_slug $c_mark" "$c_slug" "$c_path"
    done < <(printf '%s\n' "$pick" | sed '1d')
    ;;
  busy)
    add_row other-request "別の依頼を書く" "" ""
    add_row wait "保持中の実行が終わってから、もう一度依頼する" "" ""
    ;;
esac

if printf '%s\n' "$retro" | grep -q '^TARGET'$'\t'; then
  add_row retro "振り返り" "" ""
fi

if [[ "$cmd" == "build" ]]; then
  printf 'state=%s\n' "$state"
  if [[ ${#rows[@]} -eq 0 ]]; then
    printf 'prompt=free-text\n'
    exit 0
  fi
  i=0
  for row in "${rows[@]}"; do
    i=$((i + 1))
    printf '%s\t%s\n' "$i" "${row//$US/$'\t'}"
  done
  exit 0
fi

emit() { # <kind> <slug> <path>
  printf 'kind=%s\tslug=%s\tpath=%s\n' "$1" "$2" "$3"
  exit 0
}
reprompt() {
  printf 'reprompt\n'
  exit 1
}

trimmed="$(printf '%s' "$answer" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
if [[ "$trimmed" =~ ^[0-9]+\.?$ ]]; then
  n="${trimmed%.}"
  n=$((10#$n))
  if ((n >= 1 && n <= ${#rows[@]})); then
    IFS="$US" read -r k _label s p <<<"${rows[n - 1]}"
    emit "$k" "$s" "$p"
  fi
  reprompt
fi
if [[ "$trimmed" == "振り返り" ]]; then
  emit retro "" ""
fi
if [[ "$state" == "choose" ]]; then
  [[ -n "$trimmed" ]] || reprompt
  for row in "${rows[@]+"${rows[@]}"}"; do
    IFS="$US" read -r k _label s p <<<"$row"
    [[ "$k" == "session" ]] || continue
    if [[ "$trimmed" == "$s" || "$trimmed" == "$p" ]]; then
      emit "$k" "$s" "$p"
    fi
  done
  reprompt
fi
[[ -n "$trimmed" ]] || reprompt
emit free-text "" ""
