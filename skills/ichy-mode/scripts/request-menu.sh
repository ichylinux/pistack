#!/usr/bin/env bash
# Build the numbered list shown when no request is given, and resolve an answer.
#
#   request-menu.sh build   [--save <file>] [--pick-out <file>] [--asks-out <file>] [--retro-out <file>]
#                           [--retros-out <file>] [--open-out <file>] [--cleanup-out <file>]
#                           [--kinds <kind,...>]
#   request-menu.sh resolve --answer "<answer>" --from <file>
#
# build runs pick-resume-session.sh, list-in-progress-asks.sh,
# list-retro-targets.sh, list-retros.sh, and the dry run of cleanup-reviews.sh
# with no argument (<cwd>/.pistack/...) and does not decide anything they decide. In the resume state it also runs
# list-open-sessions.sh with no argument. It marks each session dirty or clean
# with the rule pick-resume-session.sh uses (session-scope-lib.sh): dirty when
# a SPEC / REVIEW / ASK file of the slug is uncommitted, or when the file to
# resume (that session's own row) cites an uncommitted path; clean otherwise.
# --pick-out, --asks-out, --retro-out, --retros-out, --open-out, and --cleanup-out read a saved stdout of
# that script instead of running it. A line of --open-out may have a fourth
# column, dirty or clean; then the rule is not run for it. --save <file> also writes the build
# stdout to <file>.
# --kinds <kind,...> (build only) keeps only the rows of those kinds (comma
# separated); the numbers count the kept rows only, and --save gets the same
# list. The state line does not change. With no kept row, the second line is
# prompt=free-text. Without --kinds, every row is listed.
#
# build stdout: the first line is state=<no open session|resume|choose|busy>.
# Each next line is one numbered row:
#   <n> TAB <kind> TAB <label> TAB <slug> TAB <absolute path>
# kind is ask, resume, session, handoff, other-request, wait, retro, adr, or cleanup. The order: ASK
# rows first (newest first, with （保持 <host>/<harness>:<owner>） appended when the
# slug's claim is held; /<harness> is left out when the claim does not have it),
# then the rows of the state (resume: every open session, one row each, the
# session to resume first as kind resume and the others as kind session in
# list-open-sessions.sh order; choose: one session row per line; a session row's label is <state> <slug> <dirty|clean>;
# busy: 保持中のセッション（handoff）/ 別の依頼を書く / 保持中の実行が終わってから、もう一度依頼する;
# no open session: none), then 振り返り when there is at least one TARGET,
# then ADRにまとめる when list-retros.sh succeeds and prints at least one line
# (when list-retros.sh fails, its stderr is kept and the adr row is omitted),
# then 解決済みを掃除して when the dry run would delete at least one abandoned ASK
# (when the dry run fails, one stderr line says so and the row is omitted).
# slug and path are empty when a row has none. With no row, the second line is
# prompt=free-text.
#
# resolve reads the list that build saved with --save (--from <file>) and does
# not build it again, so the numbers are the ones that were shown. It prints one
# line for the answer:
#   kind=<kind> TAB slug=<slug> TAB path=<path>
# A number selects that row. The exact text 振り返り is kind=retro, and the exact
# text ADRにまとめる is kind=adr, and the exact text 解決済みを掃除して is
# kind=cleanup. In the choose state, other text selects the
# session row whose slug or path equals it (ASK rows are chosen by number only);
# no match prints reprompt and exits 1.
# In the other states, other text is the user's own request:
# kind=free-text with an empty slug and path. A number with no row prints
# reprompt and exits 1. In every state, two or more numbers (separated by a
# comma, 、, ・, と, a space, or a range mark such as - or 〜) print multiple and
# exit 1: ichy-mode handles one task per run, and several tasks are for
# ichy-durable. Exit 2 on a usage error (including resolve without
# --from, or a --from file that does not exist), 3 when a required input script
# or a saved input file fails (list-retros.sh and cleanup-reviews.sh failures only omit their row) or
# the --from file is not a saved list.
set -euo pipefail

HERE="${BASH_SOURCE[0]%/*}"
CLEANUP="$HERE/../../ichy-cleanup/scripts"
RETRO="$HERE/../../ichy-retrospective/scripts"
ADR="$HERE/../../ichy-adr/scripts"

usage() {
  cat >&2 <<'USAGE'
usage: request-menu.sh build   [--save <file>] [--pick-out <file>] [--asks-out <file>] [--retro-out <file>]
                               [--retros-out <file>] [--open-out <file>] [--cleanup-out <file>]
                               [--kinds <kind,...>]
       request-menu.sh resolve --answer "<answer>" --from <file>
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
retros_out=""
has_retros_out=0
cleanup_out=""
has_cleanup_out=0
open_out=""
answer=""
has_answer=0
save=""
from=""
has_input=0
kinds=""
has_kinds=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --pick-out | --asks-out | --retro-out | --retros-out | --open-out | --cleanup-out | --answer | --save | --from | --kinds)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      case "$1" in
        --pick-out) pick_out="$2"; has_input=1 ;;
        --asks-out) asks_out="$2"; has_input=1 ;;
        --retro-out) retro_out="$2"; has_input=1 ;;
        --retros-out) retros_out="$2"; has_retros_out=1; has_input=1 ;;
        --open-out) open_out="$2"; has_input=1 ;;
        --cleanup-out) cleanup_out="$2"; has_cleanup_out=1; has_input=1 ;;
        --answer) answer="$2"; has_answer=1 ;;
        --save) save="$2" ;;
        --from) from="$2" ;;
        --kinds) kinds="$2"; has_kinds=1 ;;
      esac
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
if [[ "$cmd" == "resolve" ]]; then
  if [[ "$has_answer" -ne 1 || -z "$from" || -n "$save" || "$has_input" -eq 1 || "$has_kinds" -eq 1 ]]; then
    usage
    exit 2
  fi
  if [[ ! -f "$from" ]]; then
    echo "request-menu: no saved list: $from (run request-menu.sh build --save <file> first)" >&2
    exit 2
  fi
fi
if [[ "$cmd" == "build" && ( "$has_answer" -eq 1 || -n "$from" ) ]]; then
  usage
  exit 2
fi

if [[ "$has_kinds" -eq 1 ]]; then
  kind_re='(ask|resume|session|handoff|other-request|wait|retro|adr|cleanup)'
  if [[ ! "$kinds" =~ ^${kind_re}(,${kind_re})*$ ]]; then
    echo "request-menu: unknown kind in --kinds: $kinds" >&2
    usage
    exit 2
  fi
fi

# 行の内部表現は US（\x1f）区切り。タブは空欄が詰まるので使わない。
US=$'\x1f'
rows=()
add_row() { # <kind> <label> <slug> <path>
  [[ -z "$kinds" || ",$kinds," == *",$1,"* ]] || return 0
  rows+=("$1$US$2$US$3$US$4")
}

# resolve: 保存した一覧だけを読む。入力を作り直さない。
if [[ "$cmd" == "resolve" ]]; then
  saved="$(cat "$from")" || { echo "request-menu: cannot read $from" >&2; exit 3; }
  first="${saved%%$'\n'*}"
  state="${first#state=}"
  case "$first" in
    "state=no open session" | state=resume | state=choose | state=busy) ;;
    *)
      echo "request-menu: not a saved list: $from" >&2
      exit 3
      ;;
  esac
  i=0
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != "prompt=free-text" ]] || continue
    IFS="$US" read -r n k label s p <<<"${line//$'\t'/$US}"
    i=$((i + 1))
    if [[ "$n" != "$i" || -z "$k" ]]; then
      echo "request-menu: not a saved list: $from" >&2
      exit 3
    fi
    add_row "$k" "$label" "$s" "$p"
  done < <(printf '%s\n' "$saved" | sed '1d')
fi

read_input() { # <saved file or empty> <script> [<explicit flag: 0|1>]
  if [[ "${3:-0}" -eq 1 || -n "$1" ]]; then
    if [[ -z "$1" || -d "$1" ]]; then
      echo "request-menu: cannot read $1" >&2
      exit 3
    fi
    cat "$1" || { echo "request-menu: cannot read $1" >&2; exit 3; }
    return 0
  fi
  bash "$2" || { echo "request-menu: ${2##*/} failed" >&2; exit 3; }
}

if [[ "$cmd" == "build" ]]; then
  pick="$(read_input "$pick_out" "$CLEANUP/pick-resume-session.sh")"
  asks="$(read_input "$asks_out" "$CLEANUP/list-in-progress-asks.sh")"
  retro="$(read_input "$retro_out" "$RETRO/list-retro-targets.sh")"
  if [[ "$has_retros_out" -eq 1 ]]; then
    retros="$(read_input "$retros_out" "" 1)"
  elif ! retros="$(bash "$ADR/list-retros.sh")"; then
    retros=""
  fi
  # stderr の警告は、同じドライランを使う list-retro-targets.sh が既に出している。
  if [[ "$has_cleanup_out" -eq 1 ]]; then
    cleanup="$(read_input "$cleanup_out" "" 1)"
  elif ! cleanup="$(bash "$CLEANUP/cleanup-reviews.sh" 2>/dev/null)"; then
    echo "request-menu: cleanup-reviews.sh failed; the cleanup row is omitted" >&2
    cleanup=""
  fi

  first="${pick%%$'\n'*}"
  state="${first%%$'\t'*}"
  case "$state" in
    "no open session" | resume | choose | busy) ;;
    *)
      echo "request-menu: unknown pick-resume-session.sh output: $first" >&2
      exit 3
      ;;
  esac

  ask_slug() {
    local base="${1##*/}"
    if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-ASK\.md$ ]]; then
      printf '%s\n' "${BASH_REMATCH[1]}"
    fi
  }

  source "$CLEANUP/claim.sh"
  # pick-resume-session.sh prints host:owner. The harness is added only when the
  # claim still names that holder; a path from --pick-out may have no claim.
  busy_holder() { # <host:owner> <slug> <path>
    local file
    file="$(claim_file_for_sessions "$(dirname "$3")" "$2")"
    if [[ -f "$file" && ! -L "$file" && -r "$file" ]]; then
      claim_load "$file"
      if [[ "$CLAIM_HOST:$CLAIM_OWNER" == "$1" ]]; then
        claim_holder
        return 0
      fi
    fi
    printf '%s\n' "$1"
  }

  if [[ -n "$asks" ]]; then
    while IFS=$'\t' read -r a_date a_title a_path; do
      [[ -n "$a_path" ]] || continue
      a_slug="$(ask_slug "$a_path")"
      a_label="タスクメモ「${a_title}」（${a_date}）"
      if [[ -n "$a_slug" ]]; then
        claim_classify "$(claim_file_for_sessions "$(dirname "$a_path")" "$a_slug")"
        if [[ "$CLAIM_STATE" == "held" ]]; then
          a_label="${a_label}（保持 $(claim_holder)）"
        fi
      fi
      add_row ask "$a_label" "$a_slug" "$a_path"
    done <<<"$asks"
  fi

  case "$state" in
    resume)
      IFS=$'\t' read -r _ r_state r_slug r_path <<<"$first"
      open="$(read_input "$open_out" "$CLEANUP/list-open-sessions.sh")"
      [[ "$open" != "no open session" ]] || open=""
      # pick-resume-session.sh の row_is_dirty と同じ規則: そのセッションの
      # SPEC / REVIEW / ASK が未コミットか、再開ファイル1件の引用が未コミットの差分に当たる。
      source "$CLEANUP/session-scope-lib.sh"
      load_porcelain "$(dirname "$r_path")"
      session_mark() { # <slug> <path> <saved mark or empty>
        if [[ "$3" == dirty || "$3" == clean ]]; then
          printf '%s\n' "$3"
          return 0
        fi
        local p
        for p in "${PORC[@]+"${PORC[@]}"}"; do
          if session_file_hit "$p" "$1"; then
            printf 'dirty\n'
            return 0
          fi
        done
        if [[ ${#PORC[@]} -gt 0 && -f "$2" ]] && file_cites "$2"; then
          printf 'dirty\n'
          return 0
        fi
        printf 'clean\n'
      }
      r_mark=""
      others=()
      if [[ -n "$open" ]]; then
        while IFS=$'\t' read -r o_state o_slug o_path o_mark; do
          [[ -n "$o_path" ]] || continue
          if [[ "$o_path" == "$r_path" ]]; then
            r_mark="$o_mark"
            continue
          fi
          others+=("$o_state$US$o_slug$US$o_path$US$o_mark")
        done <<<"$open"
      fi
      r_mark="$(session_mark "$r_slug" "$r_path" "$r_mark")"
      add_row resume "$r_state $r_slug $r_mark" "$r_slug" "$r_path"
      for o in "${others[@]+"${others[@]}"}"; do
        IFS="$US" read -r o_state o_slug o_path o_mark <<<"$o"
        o_mark="$(session_mark "$o_slug" "$o_path" "$o_mark")"
        add_row session "$o_state $o_slug $o_mark" "$o_slug" "$o_path"
      done
      ;;
    choose)
      while IFS=$'\t' read -r c_state c_slug c_path c_mark; do
        [[ -n "$c_path" ]] || continue
        add_row session "$c_state $c_slug $c_mark" "$c_slug" "$c_path"
      done < <(printf '%s\n' "$pick" | sed '1d')
      ;;
    busy)
      while IFS=$'\t' read -r b_kind b_state b_slug b_path b_who; do
        [[ "$b_kind" == busy && -n "$b_path" ]] || continue
        who="$(busy_holder "${b_who:-?}" "$b_slug" "$b_path")"
        add_row handoff "引き継ぐ ${b_state} ${b_slug}（保持 ${who}）" "$b_slug" "$b_path"
      done < <(printf '%s\n' "$pick" | sed '1d')
      add_row other-request "別の依頼を書く" "" ""
      add_row wait "保持中の実行が終わってから、もう一度依頼する" "" ""
      ;;
  esac

  if grep -q '^TARGET'$'\t' <<<"$retro"; then
    add_row retro "振り返り" "" ""
  fi
  if [[ -n "${retros//[[:space:]]/}" ]]; then
    add_row adr "ADRにまとめる" "" ""
  fi
  # 消せるかどうかは cleanup-reviews.sh が決める。ここでは DELETE の行の status だけを読む。
  if grep -q '^DELETE \[ASK\]\[abandoned *\]' <<<"$cleanup"; then
    add_row cleanup "解決済みを掃除して" "" ""
  fi

  print_list() {
    printf 'state=%s\n' "$state"
    if [[ ${#rows[@]} -eq 0 ]]; then
      printf 'prompt=free-text\n'
      return 0
    fi
    local i=0 row
    for row in "${rows[@]}"; do
      i=$((i + 1))
      printf '%s\t%s\n' "$i" "${row//$US/$'\t'}"
    done
  }
  out="$(print_list)"
  if [[ -n "$save" ]]; then
    printf '%s\n' "$out" >"$save" || { echo "request-menu: cannot write $save" >&2; exit 3; }
  fi
  printf '%s\n' "$out"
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
# [[:space:]] が全角空白に一致するかはロケールで変わるので、先に半角へ置き換える。
wide=$'\xe3\x80\x80'
numbers="$(printf '%s' "${trimmed//$wide/ }" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
if [[ "$numbers" =~ ^[0-9]+\.?$ ]]; then
  n="${numbers%.}"
  n=$((10#$n))
  if ((n >= 1 && n <= ${#rows[@]})); then
    IFS="$US" read -r k _label s p <<<"${rows[n - 1]}"
    emit "$k" "$s" "$p"
  fi
  reprompt
fi
# 複数の番号。ロケールに依らず一致させるため、マルチバイトの区切りは文字クラスに入れない。
sep='([[:space:]]*(,|，|、|・|と|-|~|〜|～)[[:space:]]*|[[:space:]]+)'
if [[ "$numbers" =~ ^[0-9]+\.?(${sep}[0-9]+\.?)+$ ]]; then
  printf 'multiple\n'
  exit 1
fi
if [[ "$trimmed" == "振り返り" ]]; then
  emit retro "" ""
fi
if [[ "$trimmed" == "ADRにまとめる" ]]; then
  emit adr "" ""
fi
if [[ "$trimmed" == "解決済みを掃除して" ]]; then
  emit cleanup "" ""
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
