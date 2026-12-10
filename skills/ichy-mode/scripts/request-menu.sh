#!/usr/bin/env bash
# Build or resolve the no-request numbered menu for ichy-mode.
#
#   request-menu.sh build [dir]
#   request-menu.sh resolve --answer "<input>" [dir]
#   request-menu.sh print [dir]
#
# dir is passed to pick-resume-session.sh / list-in-progress-asks.sh /
# list-retro-targets.sh the same way those scripts accept it (empty /
# .pistack / ./.pistack → <cwd>/.pistack/sessions). This script does not
# re-decide resume / choose / busy; it only assembles numbers.
#
# build stdout:
#   state=<no open session|resume|choose|busy>
#   then either prompt=free-text, or one row per choice:
#     <n> TAB <kind> TAB <label> TAB <slug> TAB <path>
#   kind is ask|resume|implement|spec-only|session|other-request|wait|retro
#
# resolve stdout (exit 0):
#   kind=<...> TAB slug=<...> TAB path=<...> [TAB request=<...>]
# On an unusable answer: exit 1 and stdout is exactly "reprompt".
#
# print stdout is the chat text PdM should show as-is (no extra rows).
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PICK="$script_dir/../../ichy-cleanup/scripts/pick-resume-session.sh"
ASKS="$script_dir/../../ichy-cleanup/scripts/list-in-progress-asks.sh"
RETRO="$script_dir/../../ichy-retrospective/scripts/list-retro-targets.sh"

usage() {
  echo "usage: $(basename "$0") build|print [dir]" >&2
  echo "       $(basename "$0") resolve --answer \"<input>\" [dir]" >&2
  exit 2
}

[[ -f "$PICK" && -f "$ASKS" && -f "$RETRO" ]] || {
  echo "request-menu: missing helper script" >&2
  exit 3
}

ask_name_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-ASK\.md$'

slug_from_ask_path() {
  local base="${1##*/}"
  [[ "$base" =~ $ask_name_re ]] || {
    printf ''
    return 0
  }
  printf '%s' "${BASH_REMATCH[2]}"
}

# Fill MENU_N / MENU_KIND / MENU_LABEL / MENU_SLUG / MENU_PATH and STATE / FREE_TEXT.
build_menu() {
  local dir_arg=()
  if [[ $# -ge 1 ]]; then
    dir_arg=("$1")
  fi

  local pick_out asks_out retro_out
  pick_out="$(bash "$PICK" "${dir_arg[@]+"${dir_arg[@]}"}")"
  asks_out="$(bash "$ASKS" "${dir_arg[@]+"${dir_arg[@]}"}")"
  # list-retro-targets may run cleanup dry-run; failures must surface.
  retro_out="$(bash "$RETRO" "${dir_arg[@]+"${dir_arg[@]}"}")"

  local has_retro=0
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    [[ -n "${line:-}" ]] || continue
    case "$line" in
      TARGET$'\t'*) has_retro=1; break ;;
    esac
  done <<<"$retro_out"

  STATE=""
  FREE_TEXT=0
  MENU_N=()
  MENU_KIND=()
  MENU_LABEL=()
  MENU_SLUG=()
  MENU_PATH=()

  local first rest
  first="$(printf '%s\n' "$pick_out" | head -n1)"
  rest="$(printf '%s\n' "$pick_out" | tail -n +2)"

  case "$first" in
    "no open session") STATE="no open session" ;;
    resume$'\t'*) STATE="resume" ;;
    choose) STATE="choose" ;;
    busy) STATE="busy" ;;
    *)
      echo "request-menu: unexpected pick-resume output: $first" >&2
      exit 1
      ;;
  esac

  local n=0
  add_row() { # kind label slug path
    n=$((n + 1))
    MENU_N+=("$n")
    MENU_KIND+=("$1")
    MENU_LABEL+=("$2")
    MENU_SLUG+=("${3:-}")
    MENU_PATH+=("${4:-}")
  }

  # ASK rows first (all states).
  while IFS=$'\t' read -r date title path || [[ -n "${date:-}" ]]; do
    [[ -n "${date:-}" ]] || continue
    [[ -n "${path:-}" ]] || continue
    local slug
    slug="$(slug_from_ask_path "$path")"
    add_row "ask" "タスクメモ「${title}」（${date}）" "$slug" "$path"
  done <<<"$asks_out"

  case "$STATE" in
    "no open session")
      # Fixed choices (実装して / 仕様だけ先に / …) are never added.
      ;;
    resume)
      local st slug path
      IFS=$'\t' read -r _st st slug path <<<"$first"
      add_row "resume" "\`続き\`（${slug}）" "$slug" "$path"
      add_row "implement" "\`実装して\`" "" ""
      add_row "spec-only" "\`仕様だけ先に\`" "" ""
      ;;
    choose)
      while IFS=$'\t' read -r st slug path mark || [[ -n "${st:-}" ]]; do
        [[ -n "${st:-}" ]] || continue
        add_row "session" "${st} ${slug} ${mark} ${path}" "$slug" "$path"
      done <<<"$rest"
      ;;
    busy)
      add_row "other-request" "\`別の依頼を書く\`" "" ""
      add_row "wait" "\`保持中の実行が終わってから、もう一度依頼する\`" "" ""
      ;;
  esac

  if [[ "$has_retro" -eq 1 ]]; then
    add_row "retro" "\`振り返り\`" "" ""
  fi

  if [[ "$n" -eq 0 ]]; then
    FREE_TEXT=1
  fi
}

emit_build() {
  printf 'state=%s\n' "$STATE"
  if [[ "$FREE_TEXT" -eq 1 ]]; then
    printf 'prompt=free-text\n'
    return 0
  fi
  local i
  for i in "${!MENU_N[@]}"; do
    printf '%s\t%s\t%s\t%s\t%s\n' \
      "${MENU_N[$i]}" "${MENU_KIND[$i]}" "${MENU_LABEL[$i]}" \
      "${MENU_SLUG[$i]}" "${MENU_PATH[$i]}"
  done
}

emit_print() {
  if [[ "$FREE_TEXT" -eq 1 ]]; then
    printf '依頼を文章で書いてください。\n'
    return 0
  fi
  printf '依頼が指定されていません。番号で答えてください（自由記述も可）。\n'
  local i
  for i in "${!MENU_N[@]}"; do
    printf '%s. %s\n' "${MENU_N[$i]}" "${MENU_LABEL[$i]}"
  done
}

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

resolve_answer() {
  local answer="$1"
  answer="$(trim "$answer")"
  if [[ -z "$answer" ]]; then
    printf 'reprompt\n'
    return 1
  fi

  if [[ "$FREE_TEXT" -eq 1 ]]; then
    # No numbered menu: any non-empty answer is a free-text request.
    printf 'kind=free-text\tslug=\tpath=\trequest=%s\n' "$answer"
    return 0
  fi

  # Pure number → that row.
  if [[ "$answer" =~ ^[0-9]+$ ]]; then
    local i
    for i in "${!MENU_N[@]}"; do
      if [[ "${MENU_N[$i]}" == "$answer" ]]; then
        printf 'kind=%s\tslug=%s\tpath=%s\n' \
          "${MENU_KIND[$i]}" "${MENU_SLUG[$i]}" "${MENU_PATH[$i]}"
        return 0
      fi
    done
    printf 'reprompt\n'
    return 1
  fi

  # Exact 振り返り (with or without backticks) → retro when that row exists.
  local bare="${answer#\`}"
  bare="${bare%\`}"
  if [[ "$bare" == "振り返り" ]]; then
    local i
    for i in "${!MENU_N[@]}"; do
      if [[ "${MENU_KIND[$i]}" == "retro" ]]; then
        printf 'kind=retro\tslug=\tpath=\n'
        return 0
      fi
    done
    # No retro row: treat as free-text request named 振り返り.
    printf 'kind=free-text\tslug=\tpath=\trequest=%s\n' "$answer"
    return 0
  fi

  # choose: free text matches session slug or absolute path only (not ASK).
  if [[ "$STATE" == "choose" ]]; then
    local i hits=0 hit_i=-1
    for i in "${!MENU_N[@]}"; do
      [[ "${MENU_KIND[$i]}" == "session" ]] || continue
      if [[ "${MENU_SLUG[$i]}" == "$answer" || "${MENU_PATH[$i]}" == "$answer" ]]; then
        hits=$((hits + 1))
        hit_i=$i
      fi
    done
    if [[ "$hits" -eq 1 ]]; then
      printf 'kind=%s\tslug=%s\tpath=%s\n' \
        "${MENU_KIND[$hit_i]}" "${MENU_SLUG[$hit_i]}" "${MENU_PATH[$hit_i]}"
      return 0
    fi
    if [[ "$hits" -gt 1 ]]; then
      printf 'reprompt\n'
      return 1
    fi
  fi

  # Any other free text is a new request (outside the list).
  printf 'kind=free-text\tslug=\tpath=\trequest=%s\n' "$answer"
  return 0
}

cmd="${1:-}"
shift || true

case "$cmd" in
  build)
    [[ $# -le 1 ]] || usage
    build_menu "$@"
    emit_build
    ;;
  print)
    [[ $# -le 1 ]] || usage
    build_menu "$@"
    emit_print
    ;;
  resolve)
    answer=""
    dir=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --answer)
          [[ $# -ge 2 ]] || usage
          answer="$2"
          shift 2
          ;;
        --answer=*)
          answer="${1#--answer=}"
          shift
          ;;
        -*)
          usage
          ;;
        *)
          [[ -z "$dir" ]] || usage
          dir="$1"
          shift
          ;;
      esac
    done
    [[ -n "$answer" ]] || usage
    if [[ -n "$dir" ]]; then
      build_menu "$dir"
    else
      build_menu
    fi
    resolve_answer "$answer"
    ;;
  *)
    usage
    ;;
esac
