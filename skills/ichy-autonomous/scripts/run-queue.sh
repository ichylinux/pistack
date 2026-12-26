#!/usr/bin/env bash
# Create a durable run queue and inspect a session's state by slug.
#
#   run-queue.sh create --slug <slug> [--slug <slug> ...]
#   run-queue.sh state --slug <slug>
#   run-queue.sh phases --slug <slug>
#
# create validates every slug against <cwd>/.pistack/sessions (ready ASK or an
# open session row, and no in-progress ASK), refuses duplicates and existing run
# IDs, and writes <cwd>/.pistack/tmp/runs/<id>/queue (mode 600, dir 700).
# ID is $ICHY_DURABLE_RUN_ID when non-empty, else YYYYMMDD-HHMMSS-<pid>.
#
# state prints the first matching row for <slug>:
#   1. open session row     -> resume\t<file>
#   2. non-superseded SPEC  -> resume\t<latest SPEC>
#   3. any REVIEW           -> stuck\t<latest REVIEW>
#   4. ready or done ASK    -> start\t<ASK>
#   5. in-progress ASK      -> ask-open\t<ASK>
#   6. none of the above    -> done
#
# phases prints the slugs of the phases before <slug>, one per line in phase
# order. They come from the "## 前提" section of the slug's ASK (in-progress,
# ready or done): the "- フェーズ: <n>/<total>" line gives n, and each line that
# is "フェーズ<k> ..." with k < n, after blanks and one list mark, is a title. A
# last line "?" means that a phase from 1 to n-1 is not listed. Nothing is
# printed when there is no ASK or no "- フェーズ:" line.
#
# Exit: 0 ok / 1 validation failure in create / 2 usage error.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/../../.." && pwd)"
cleanup_scripts="$repo_root/skills/ichy-cleanup/scripts"
ask_scripts="$repo_root/skills/ichy-ask/scripts"
# shellcheck source=../../ichy-cleanup/scripts/claim.sh
source "$cleanup_scripts/claim.sh"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die_usage() {
  printf 'run-queue: %s\n' "$*" >&2
  exit 2
}

die_create() {
  printf 'run-queue: %s\n' "$*" >&2
  exit 1
}

fm_title() { # <file>
  local file="$1"
  [[ -f "$file" ]] || return 0
  awk '
    NR == 1 && $0 == "---" { fm = 1; next }
    fm && $0 == "---" { exit }
    fm && /^title:[[:space:]]*/ {
      v = $0
      sub(/^title:[[:space:]]*/, "", v)
      sub(/[[:space:]]*$/, "", v)
      if (length(v) >= 2 && substr(v, 1, 1) == "\"" && substr(v, length(v), 1) == "\"") {
        v = substr(v, 2, length(v) - 2)
        gsub(/\\"/, "\"", v)
        gsub(/\\\\/, "\\", v)
      } else if (length(v) >= 2 && substr(v, 1, 1) == "\047" && substr(v, length(v), 1) == "\047") {
        v = substr(v, 2, length(v) - 2)
      }
      gsub(/[\t\r\n]+/, " ", v)
      print v
      exit
    }
  ' "$file"
}

open_session_for_slug() { # <open_lines> <slug>
  local lines="$1" target="$2" st sl p
  [[ -n "$lines" && "$lines" != "no open session" ]] || return 1
  while IFS=$'\t' read -r st sl p; do
    [[ -n "$st" ]] || continue
    if [[ "$sl" == "$target" ]]; then
      printf '%s\n' "$p"
      return 0
    fi
  done <<<"$lines"
  return 1
}

cmd_create() {
  local slugs=() s existing
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h | --help)
        usage
        exit 0
        ;;
      --slug)
        [[ $# -ge 2 ]] || die_usage "--slug requires a value"
        slugs+=("$2")
        shift 2
        ;;
      --slug=*)
        slugs+=("${1#*=}")
        shift
        ;;
      *)
        die_usage "unknown argument for create: $1"
        ;;
    esac
  done

  [[ ${#slugs[@]} -gt 0 ]] || die_usage "create requires at least one --slug"

  local run_id="${ICHY_DURABLE_RUN_ID:-}"
  if [[ -z "$run_id" ]]; then
    run_id="$(date +%Y%m%d-%H%M%S)-$$"
  fi
  if [[ ! "$run_id" =~ ^[0-9]{8}-[0-9]{6}-[0-9]+$ ]]; then
    die_create "invalid run id: $run_id"
  fi

  local runs_dir="$PWD/.pistack/tmp/runs"
  local run_dir="$runs_dir/$run_id"

  if [[ -e "$run_dir" || -L "$run_dir" ]]; then
    die_create "run id already exists: $run_id"
  fi

  local open_lines=""
  open_lines="$(bash "$cleanup_scripts/list-open-sessions.sh" 2>/dev/null || true)"

  local seen=() titles=() open_path ready_line ready_path title
  for s in "${slugs[@]}"; do
    if ! claim_slug_ok "$s"; then
      die_create "invalid slug: $s"
    fi
    for existing in ${seen[@]+"${seen[@]}"}; do
      if [[ "$existing" == "$s" ]]; then
        die_create "duplicate slug: $s"
      fi
    done
    seen+=("$s")

    if bash "$ask_scripts/find-ask.sh" --slug "$s" --status in-progress >/dev/null 2>&1; then
      die_create "ASK is still in-progress for slug: $s"
    fi

    open_path="$(open_session_for_slug "$open_lines" "$s" || true)"
    ready_path=""
    if ready_line="$(bash "$ask_scripts/find-ask.sh" --slug "$s" --status ready 2>/dev/null)"; then
      IFS=$'\t' read -r _ _ ready_path <<<"$ready_line"
    fi

    if [[ -z "$open_path" && -z "$ready_path" ]]; then
      die_create "no ready ASK or open session for slug: $s"
    fi

    title=""
    if [[ -n "$open_path" ]]; then
      title="$(fm_title "$open_path")"
    fi
    if [[ -z "$title" && -n "$ready_path" ]]; then
      title="$(fm_title "$ready_path")"
    fi
    if [[ -z "$title" ]]; then
      title="$s"
    fi
    titles+=("$title")
  done

  claim_ensure_tmp_dir "$PWD/.pistack" "runs" "run-queue" || exit 1
  mkdir "$run_dir"
  chmod 700 "$run_dir"

  local abs_run_dir tmp_q i
  abs_run_dir="$(cd "$run_dir" && pwd -P)"
  tmp_q="$(mktemp "$abs_run_dir/.queue.XXXXXX")"
  {
    printf 'version=1\n'
    i=0
    while [[ "$i" -lt ${#slugs[@]} ]]; do
      printf 'pending\t0\t%s\t%s\n' "${slugs[$i]}" "${titles[$i]}"
      i=$((i + 1))
    done
  } >"$tmp_q"
  chmod 600 "$tmp_q"
  mv -f "$tmp_q" "$abs_run_dir/queue"

  local next_hint
  if [[ -n "${ICHY_DURABLE_RUN_ID:-}" ]]; then
    next_hint="このセッションを終了すると無人ループが始まる"
  else
    next_hint="ichy-durable --queue $run_id"
  fi

  printf 'queue=%s/queue\n' "$abs_run_dir"
  printf 'next=%s\n' "$next_hint"
}

cmd_state() {
  local slug="" has_slug=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h | --help)
        usage
        exit 0
        ;;
      --slug)
        [[ $# -ge 2 ]] || die_usage "--slug requires a value"
        slug="$2"
        has_slug=1
        shift 2
        ;;
      --slug=*)
        slug="${1#*=}"
        has_slug=1
        shift
        ;;
      *)
        die_usage "unknown argument for state: $1"
        ;;
    esac
  done

  [[ "$has_slug" -eq 1 ]] || die_usage "state requires --slug <slug>"
  claim_slug_ok "$slug" || die_usage "invalid slug: $slug"

  local open_lines open_path spec_path review_path ask_line ask_path
  open_lines="$(bash "$cleanup_scripts/list-open-sessions.sh" 2>/dev/null || true)"
  if open_path="$(open_session_for_slug "$open_lines" "$slug")"; then
    printf 'resume\t%s\n' "$open_path"
    return 0
  fi

  if spec_path="$(bash "$cleanup_scripts/latest-session-file.sh" --slug "$slug" --kind SPEC 2>/dev/null)"; then
    printf 'resume\t%s\n' "$spec_path"
    return 0
  fi

  if review_path="$(bash "$cleanup_scripts/latest-session-file.sh" --slug "$slug" --kind REVIEW 2>/dev/null)" ||
    review_path="$(bash "$cleanup_scripts/latest-session-file.sh" --slug "$slug" --kind REVIEW --include-superseded 2>/dev/null)"; then
    printf 'stuck\t%s\n' "$review_path"
    return 0
  fi

  if ask_line="$(bash "$ask_scripts/find-ask.sh" --slug "$slug" --status ready,done 2>/dev/null)"; then
    IFS=$'\t' read -r _ _ ask_path <<<"$ask_line"
    printf 'start\t%s\n' "$ask_path"
    return 0
  fi

  if ask_line="$(bash "$ask_scripts/find-ask.sh" --slug "$slug" --status in-progress 2>/dev/null)"; then
    IFS=$'\t' read -r _ _ ask_path <<<"$ask_line"
    printf 'ask-open\t%s\n' "$ask_path"
    return 0
  fi

  printf 'done\n'
}

phase_titles() { # <ask> ; prints <n> TAB "" first, then <k> TAB <title> for every k < n
  awk '
    { sub(/\r$/, "") }
    /^## / {
      if (in_section) exit
      in_section = ($0 ~ /^## 前提[ \t]*$/)
      next
    }
    !in_section { next }
    !n && /^- フェーズ:[ \t]*[0-9]+\/[0-9]+/ {
      n = $0
      sub(/^- フェーズ:[ \t]*/, "", n)
      n = n + 0
      next
    }
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      sub(/^([-*]|[0-9]+\.)[ \t]+/, "", line)
      sub(/[ \t]+$/, "", line)
      if (line !~ /^フェーズ[0-9]+ /) next
      k = line
      sub(/^フェーズ/, "", k)
      count++
      num[count] = k + 0
      title[count] = line
    }
    END {
      if (!n) exit
      printf "%d\t\n", n
      for (i = 1; i <= count; i++) if (num[i] < n) printf "%d\t%s\n", num[i], title[i]
    }
  ' "$1"
}

cmd_phases() {
  local slug="" has_slug=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -h | --help)
        usage
        exit 0
        ;;
      --slug)
        [[ $# -ge 2 ]] || die_usage "--slug requires a value"
        slug="$2"
        has_slug=1
        shift 2
        ;;
      --slug=*)
        slug="${1#*=}"
        has_slug=1
        shift
        ;;
      *)
        die_usage "unknown argument for phases: $1"
        ;;
    esac
  done

  [[ "$has_slug" -eq 1 ]] || die_usage "phases requires --slug <slug>"
  claim_slug_ok "$slug" || die_usage "invalid slug: $slug"

  local ask_line ask_path found n k title seen=0 last=0
  ask_line="$(bash "$ask_scripts/find-ask.sh" --slug "$slug" --status in-progress,ready,done 2>/dev/null)" || return 0
  IFS=$'\t' read -r _ _ ask_path <<<"$ask_line"
  found="$(phase_titles "$ask_path")"
  [[ -n "$found" ]] || return 0
  n="${found%%$'\t'*}"

  while IFS=$'\t' read -r k title; do
    [[ -n "$title" ]] || continue
    if (( k > last )); then
      seen=$((seen + 1))
      last="$k"
    fi
    bash "$cleanup_scripts/session-slug.sh" "$title"
  done < <(printf '%s\n' "$found" | sed 1d | sort -s -n -k 1,1)
  if (( seen < n - 1 )); then
    printf '?\n'
  fi
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi

subcmd="$1"
shift
case "$subcmd" in
  -h | --help)
    usage
    exit 0
    ;;
  create)
    cmd_create "$@"
    ;;
  state)
    cmd_state "$@"
    ;;
  phases)
    cmd_phases "$@"
    ;;
  *)
    die_usage "unknown subcommand: $subcmd"
    ;;
esac
