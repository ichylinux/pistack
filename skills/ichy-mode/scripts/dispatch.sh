#!/usr/bin/env bash
# Run an ichy-* skill as an isolated subagent (child pi process).
#
#   dispatch.sh <review|fix|spec|execute|cleanup|retro> [options]
#
# Options:
#   --task <text>        Task text for the subagent. If omitted, read stdin.
#   --task-file <path>   Read the task text from a file.
#   --title <title>      Review title; required for review/fix/retro/spec.
#                        Embedded in the child's instructions.
#   --cwd <dir>          Working directory for the child. Default: current dir.
#   --timeout <seconds>  Hard timeout. Default: $ICHY_MODE_TIMEOUT or 1800.
#   --dry-run            Print the resolved invocation; start nothing.
#   --keep-tmp           Keep the temp dir (instructions/task/stdout/stderr).
#   --verbose            Print the argv and the child's stderr tail.
#   --label <text>       Show <text> instead of the model label in the stderr
#                        line and the title state (parallel candidates use the
#                        pool name, e.g. `pool #1`).
#   --async              Start the child in the background and return at once.
#                        Prints `dispatch-async: <out_dir>` on stdout and exits 0.
#                        The child's stdout / stderr go to <out_dir>/stdout and
#                        <out_dir>/stderr; its exit status is written to
#                        <out_dir>/status when it ends (dispatch-await.sh waits).
#   --out-dir <dir>      Directory for --async output. Default: a new directory
#                        under ${TMPDIR:-/tmp}. The caller removes it.
#
# The child gets the target skill's SKILL.md (or SKILL.en.md when the prompt
# language is en and that file exists) as an appended system prompt
# (`<skill-dir>` resolves to that skill's real directory), a restricted tool
# list, and ICHY_MODE_SUBAGENT=1 so it cannot dispatch another subagent.
#
# Model (first match wins): ICHY_MODE_PROVIDER / ICHY_MODE_MODEL /
# ICHY_MODE_THINKING (the PdM passes the entry it picked from the ichy-setup
# model list and the effort it chose), then the parent's PI_PROVIDER /
# PI_MODEL. Effort without ICHY_MODE_THINKING: the start effort of the
# ichy-mode snapshot (`ichy-models.sh range` baseline_effort), and only when
# the snapshot has no start effort, the parent's PI_REASONING_LEVEL. Every
# origin (explicit, start, parent) is lowered to max_effort, and off/none
# passes no level.
# max_effort is `ichy-models.sh get max_effort`; missing, non-zero, empty, or
# not one of the eight levels means high. models.conf holds no role settings, so an
# empty or missing list means the child inherits the parent. cfg_role is the
# strength-range role of the step (execute/fix=implementer, review=reviewer,
# cleanup=staff, retro/spec=techlead). spec runs ichy-execute, SPEC only.
# ICHY_MODE_PI_ARGS appends raw argv (split, no globs); ICHY_PI overrides pi.
#
# A real run also prints one stderr line before the child starts:
# `dispatch: model <role> <skill> <label>` (same resolution; inherit when the
# model is empty). The skill, label, and role go to a state file (${TMPDIR:-/tmp} or
# $ICHY_MODE_TITLE_STATE), keyed by the repo and the parent session, and the
# file is removed when the child exits. A write failure only warns: the child
# still starts. --dry-run does neither. --verbose still prints argv. Child
# stderr is tailed only with --verbose or when the child fails.
#
# Exit: 0 ok / 2 usage / 3 prerequisite missing (pi or the target SKILL.md) /
#       4 nested dispatch / 5 usage limit / 6 provider interrupted / 124 timeout /
#       otherwise the child.
# Usage limit is exit 5 only when the [pi] model list (pool) is set and
# readable and the child stderr matches a terminal pattern. stderr then gains
# `dispatch: usage limit`. An unset or unreadable list keeps the child
# status. 0 and 124 stay even when the pattern matches. Any other child
# status, including 2, 3, 4, and 5, can become 5. Exit 5 without that line
# is the child's own failure.
# Provider interrupted is exit 6 under the same conditions, when the stderr is
# not a usage limit and its end is a dropped provider connection or temporary
# throttling (`quota-fallback.sh interrupted`). stderr then gains
# `dispatch: provider interrupted (connection)` or `(rate_limit)`. Exit 6
# without that line is the child's own failure. It is never logged to
# ICHY_USAGE_LIMIT_LOG.
# When ICHY_USAGE_LIMIT_LOG is non-empty and dispatch prints `dispatch: usage limit`,
# it appends `<epoch>\t<role>\t<provider or ->\t<terminal|subscription_rate>` to
# that file (warning on stderr if unwritable while keeping exit status 5).
set -euo pipefail

# Bash reads this file while it runs. A child that rewrites the same path
# can shift the next read and stop the parent. Re-exec a private copy and
# keep sibling scripts in the original directory.
remove_dispatch_snapshot() {
  if [[ -n "${ICHY_DISPATCH_SNAPSHOT_PATH:-}" ]]; then
    rm -f "$ICHY_DISPATCH_SNAPSHOT_PATH"
  fi
}
if [[ -z "${ICHY_DISPATCH_SNAPSHOT:-}" ]]; then
  _dispatch_src="${BASH_SOURCE[0]}"
  _dispatch_dir="$(cd "$(dirname "$_dispatch_src")" && pwd)"
  _dispatch_snap="$(mktemp "${TMPDIR:-/tmp}/ichy-dispatch.XXXXXX")"
  if ! cp "$_dispatch_src" "$_dispatch_snap"; then
    rm -f "$_dispatch_snap"
    echo "dispatch: cannot snapshot $_dispatch_src" >&2
    exit 3
  fi
  export ICHY_DISPATCH_SNAPSHOT=1
  export ICHY_DISPATCH_SCRIPT_DIR="$_dispatch_dir"
  export ICHY_DISPATCH_SNAPSHOT_PATH="$_dispatch_snap"
  exec bash "$_dispatch_snap" "$@"
  _dispatch_ec=$?
  rm -f "$_dispatch_snap"
  echo "dispatch: cannot re-exec snapshot" >&2
  exit "$_dispatch_ec"
fi
trap remove_dispatch_snapshot EXIT

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

# Dispatch is flat: a subagent may not start another one.
if [[ "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
  echo "dispatch: refusing nested dispatch (subagents cannot dispatch)" >&2
  exit 4
fi

role=""
task=""
task_set=0
task_file=""
title=""
cwd="$PWD"
timeout_s="${ICHY_MODE_TIMEOUT:-1800}"
dry_run=0
keep_tmp=0
verbose=0
title_state=""
async=0
out_dir=""
label=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --task)
      [[ $# -ge 2 ]] || { echo "dispatch: --task needs a value" >&2; exit 2; }
      task="$2"
      task_set=1
      shift 2
      ;;
    --task=*)
      task="${1#*=}"
      task_set=1
      shift
      ;;
    --task-file)
      [[ $# -ge 2 ]] || { echo "dispatch: --task-file needs a value" >&2; exit 2; }
      task_file="$2"
      shift 2
      ;;
    --title)
      [[ $# -ge 2 ]] || { echo "dispatch: --title needs a value" >&2; exit 2; }
      title="$2"
      shift 2
      ;;
    --cwd)
      [[ $# -ge 2 ]] || { echo "dispatch: --cwd needs a value" >&2; exit 2; }
      cwd="$2"
      shift 2
      ;;
    --timeout)
      [[ $# -ge 2 ]] || { echo "dispatch: --timeout needs a value" >&2; exit 2; }
      timeout_s="$2"
      shift 2
      ;;
    --dry-run)
      dry_run=1
      shift
      ;;
    --verbose)
      verbose=1
      shift
      ;;
    --keep-tmp)
      keep_tmp=1
      shift
      ;;
    --async)
      async=1
      shift
      ;;
    --out-dir)
      [[ $# -ge 2 ]] || { echo "dispatch: --out-dir needs a value" >&2; exit 2; }
      out_dir="$2"
      shift 2
      ;;
    --label)
      [[ $# -ge 2 ]] || { echo "dispatch: --label needs a value" >&2; exit 2; }
      label="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      break
      ;;
    -*)
      echo "dispatch: unknown option: $1" >&2
      usage
      exit 2
      ;;
    *)
      if [[ -z "$role" ]]; then
        role="$1"
      elif [[ "$task_set" -eq 0 ]]; then
        task="$1"
        task_set=1
      else
        echo "dispatch: unexpected argument: $1" >&2
        exit 2
      fi
      shift
      ;;
  esac
done

case "$role" in
  review) skill="ichy-review" ;;
  fix) skill="ichy-fix" ;;
  spec | execute) skill="ichy-execute" ;;
  cleanup) skill="ichy-cleanup" ;;
  retro) skill="ichy-retrospective" ;;
  *)
    echo "dispatch: unknown role: ${role:-<empty>} (expected review|fix|spec|execute|cleanup|retro)" >&2
    exit 2
    ;;
esac

# Map the dispatch role onto the role whose strength range applies.
case "$role" in
  execute | fix) cfg_role="implementer" ;;
  retro | spec) cfg_role="techlead" ;;
  cleanup) cfg_role="staff" ;;
  *) cfg_role="reviewer" ;;
esac

case "$role" in
  review | fix | retro | spec)
    if [[ -z "$title" ]]; then
      echo "dispatch: --title is required for $role" >&2
      exit 2
    fi
    ;;
esac

if [[ -n "$title" ]]; then
  title="$(printf '%s' "$title" | tr '\n\r\t' '   ')"
fi

if [[ -n "${ICHY_DISPATCH_SCRIPT_DIR:-}" ]]; then
  script_dir="$ICHY_DISPATCH_SCRIPT_DIR"
else
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
skills_root="$(cd "$script_dir/../.." && pwd)"
repo_root="$(cd -P "$script_dir/../../.." && pwd -P)"
skill_dir="$skills_root/$skill"
[[ -f "$skill_dir/SKILL.md" ]] || {
  echo "dispatch: missing $skill_dir/SKILL.md" >&2
  exit 3
}

# ichy-setup is optional: a missing script simply means no model list.
models_sh="$script_dir/../../ichy-setup/scripts/ichy-models.sh"
config_get() { # <field>; prints the value, fails when unset
  local out
  [[ -x "$models_sh" ]] || return 1
  if ! out="$("$models_sh" get "$1" 2>/dev/null)"; then
    return 1
  fi
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}

# Prompt language: en only when ichy-models.sh get language prints en.
# Missing script, non-zero exit, empty output, and ja all mean ja.
prompt_language() {
  local out=""
  if [[ -x "$models_sh" ]]; then
    out="$("$models_sh" get language 2>/dev/null || true)"
  fi
  if [[ "$out" == en ]]; then
    printf 'en\n'
  else
    printf 'ja\n'
  fi
}

skill_prompt_file() { # prints the SKILL file to cat
  if [[ "$prompt_lang" == en && -f "$skill_dir/SKILL.en.md" ]]; then
    printf '%s\n' "$skill_dir/SKILL.en.md"
  else
    printf '%s\n' "$skill_dir/SKILL.md"
  fi
}

[[ -d "$cwd" ]] || { echo "dispatch: --cwd is not a directory: $cwd" >&2; exit 2; }
cwd="$(cd "$cwd" && pwd)"

case "$timeout_s" in
  '' | *[!0-9]*) echo "dispatch: --timeout must be a positive integer" >&2; exit 2 ;;
esac
[[ "$timeout_s" -gt 0 ]] || { echo "dispatch: --timeout must be a positive integer" >&2; exit 2; }

if [[ "$task_set" -eq 0 && -n "$task_file" ]]; then
  [[ -r "$task_file" ]] || { echo "dispatch: cannot read --task-file: $task_file" >&2; exit 2; }
  task="$(cat "$task_file")"
  task_set=1
fi
if [[ "$task_set" -eq 0 && ! -t 0 ]]; then
  task="$(cat)"
  task_set=1
fi
if [[ "$task_set" -eq 0 || -z "${task//[[:space:]]/}" ]]; then
  echo "dispatch: task text is required (--task, --task-file, or stdin)" >&2
  exit 2
fi

pi_bin="${ICHY_PI:-pi}"
if [[ "$dry_run" -ne 1 ]] && ! command -v "$pi_bin" >/dev/null 2>&1; then
  echo "dispatch: pi not found (set ICHY_PI or put pi on PATH)" >&2
  exit 3
fi

cleanup_dispatch() {
  # An INT/TERM trap that exits here would skip the rest of the cleanup. The
  # exit status and the child's fate are already settled when this runs.
  trap '' INT TERM
  remove_dispatch_snapshot
  if [[ -n "${title_state:-}" ]]; then
    rm -f "$title_state"
  fi
  if [[ "$keep_tmp" -eq 1 ]]; then
    printf "dispatch: kept %s\n" "$tmp_dir" >&2
  else
    rm -rf "$tmp_dir"
  fi
}

# INT/TERM during the EXIT trap, before cleanup ignores them, must not skip
# the rest of the cleanup. The handler finishes the cleanup itself.
finish_signaled() {
  cleanup_dispatch
  trap - EXIT
  exit 143
}

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/ichy-mode.XXXXXX")"
trap cleanup_dispatch EXIT

prompt_lang="$(prompt_language)"
skill_file="$(skill_prompt_file)"

sys_prompt="$tmp_dir/instructions.md"
{
  printf '# ichy-mode subagent\n\n'
  printf -- '- role: %s\n' "$skill"
  printf -- '- skill directory: %s\n' "$skill_dir"
  printf -- '- working directory: %s\n' "$cwd"
  if [[ -n "$title" ]]; then
    printf -- '- review title: %s\n' "$title"
  fi
  if [[ "$role" == "spec" ]]; then
    if [[ "$prompt_lang" == en ]]; then
      printf -- '- Scope this time: SPEC only (write the SPEC, stop after Phase 1, change no other file)\n'
    else
      printf -- '- 今回の範囲: 仕様のみ (write the SPEC, stop after Phase 1, change no other file)\n'
    fi
  fi
  printf '\nIn the instructions below, `<skill-dir>` means `%s`.\n' "$skill_dir"
  printf 'Return only the summary described by the skill (12 lines at most).\n'
  printf 'Do not start another ichy-mode subagent; dispatch is flat.\n\n---\n\n'
  cat "$skill_file"
} >"$sys_prompt"

prompt_file="$tmp_dir/task.md"
{
  printf '## Task\n\n'
  printf '%s\n' "$task"
} >"$prompt_file"

args=(--mode text --print --no-session --no-mcp --no-approve --no-skills)
args+=(--append-system-prompt "$sys_prompt")
args+=(--tools "read,bash,edit,write,grep,find,ls")

# precedence: explicit ICHY_MODE_* > inherited PI_*
provider=""
model=""
if [[ -n "${ICHY_MODE_MODEL:-}" ]]; then
  provider="${ICHY_MODE_PROVIDER:-}"
  model="$ICHY_MODE_MODEL"
elif [[ -n "${PI_MODEL:-}" ]]; then
  if [[ -n "${ICHY_MODE_PROVIDER:-}" ]]; then
    provider="$ICHY_MODE_PROVIDER"
  else
    provider="${PI_PROVIDER:-}"
  fi
  model="$PI_MODEL"
elif [[ -n "${ICHY_MODE_PROVIDER:-}" ]]; then
  provider="$ICHY_MODE_PROVIDER"
fi
if [[ -z "$model" && -n "$provider" ]]; then
  echo "dispatch: ignoring provider without model (pi requires --model with --provider)" >&2
  provider=""
fi
if [[ -n "$model" ]]; then
  if [[ -n "$provider" ]]; then
    args+=(--provider "$provider")
  fi
  args+=(--model "$model")
fi
# The start effort recorded by the ichy-mode snapshot (empty without one).
start_effort() {
  [[ -f "$models_sh" ]] || return 0
  bash "$models_sh" range implementer 2>/dev/null | sed -n 's/^baseline_effort=//p' | head -n1 || true
}

# Effort cap from models.conf. Missing script, non-zero, empty, or a word
# outside the eight levels means high.
max_effort() {
  local out=""
  if [[ -x "$models_sh" ]]; then
    out="$("$models_sh" get max_effort 2>/dev/null || true)"
  fi
  case "$out" in
    off | none | minimal | low | medium | high | xhigh | max) printf '%s\n' "$out" ;;
    *) printf 'high\n' ;;
  esac
}

effort_rank() { # <level>; off/none=0 .. max=6; unknown fails
  case "$1" in
    off | none) printf '0' ;;
    minimal) printf '1' ;;
    low) printf '2' ;;
    medium) printf '3' ;;
    high) printf '4' ;;
    xhigh) printf '5' ;;
    max) printf '6' ;;
    *) return 1 ;;
  esac
}

# cap_effort <level>: lower the level to max_effort. Empty, off, and none
# give nothing. A cap of off or none also gives nothing. Unknown words pass
# through so an invalid ICHY_MODE_THINKING is still the caller's value.
cap_effort() {
  local level="$1" cap rank_level rank_cap
  case "$level" in
    "" | off | none) printf ''; return 0 ;;
  esac
  cap="$MAX_EFFORT"
  case "$cap" in
    off | none) printf ''; return 0 ;;
  esac
  rank_level="$(effort_rank "$level")" || {
    printf '%s' "$level"
    return 0
  }
  rank_cap="$(effort_rank "$cap")" || rank_cap=4
  if [[ "$rank_level" -gt "$rank_cap" ]]; then
    printf '%s' "$cap"
  else
    printf '%s' "$level"
  fi
}

MAX_EFFORT="$(max_effort)"

thinking="${ICHY_MODE_THINKING:-}"
if [[ -z "$thinking" ]]; then
  start="$(start_effort)"
  case "$start" in
    "") thinking="${PI_REASONING_LEVEL:-}" ;;
    off | none) thinking="" ;;
    *) thinking="$start" ;;
  esac
fi
# Every origin (explicit env, start effort, parent fallback) is capped.
if [[ -n "$thinking" ]]; then
  thinking="$(cap_effort "$thinking")"
fi
if [[ -n "$thinking" ]]; then
  args+=(--thinking "$thinking")
fi

if [[ -n "${ICHY_MODE_PI_ARGS:-}" ]]; then
  extra_args=()
  set -f
  for extra in ${ICHY_MODE_PI_ARGS}; do
    extra_args+=("$extra")
  done
  set +f
  if [[ ${#extra_args[@]} -gt 0 ]]; then
    args+=("${extra_args[@]}")
  fi
fi

args+=(-- "@$prompt_file")

model_display_label() {
  if [[ -n "$label" ]]; then
    printf '%s' "$label"
    return
  fi
  if [[ -z "$model" ]]; then
    if [[ -n "$thinking" ]]; then
      printf 'inherit %s' "$thinking"
    else
      printf 'inherit'
    fi
    return
  fi
  local label_provider="$provider"
  if [[ -z "$label_provider" ]]; then
    label_provider="inherit"
  fi
  if [[ -n "$thinking" ]]; then
    printf '%s/%s %s' "$label_provider" "$model" "$thinking"
  else
    printf '%s/%s' "$label_provider" "$model"
  fi
}

title_state_path() {
  local base
  base="$(title_state_base)"
  # Parallel (--async) children share the repo and the parent session, so each
  # run gets its own file: <base>-<run id>. The extension reads the newest one.
  if [[ -n "${ICHY_MODE_RUN_ID:-}" ]]; then
    printf '%s-%s' "$base" "$ICHY_MODE_RUN_ID"
  else
    printf '%s' "$base"
  fi
}

title_state_base() {
  if [[ -n "${ICHY_MODE_TITLE_STATE:-}" ]]; then
    printf '%s' "$ICHY_MODE_TITLE_STATE"
    return
  fi
  local tmp_root="${TMPDIR:-/tmp}"
  while [[ "$tmp_root" == */ ]]; do
    tmp_root="${tmp_root%/}"
  done
  if [[ -z "$tmp_root" ]]; then
    tmp_root="/tmp"
  fi
  # The repo alone is shared by every project and session using this checkout.
  # Add the parent session id, or the parent cwd when there is none.
  local session_key="${PI_SESSION_ID:-}"
  if [[ -z "$session_key" ]]; then
    session_key="$(pwd -P 2>/dev/null || true)"
  fi
  local key
  key="$(printf '%s/%s' "$repo_root" "$session_key" | tr '/:' '_')"
  printf '%s/pistack-subagent-title-%s' "$tmp_root" "$key"
}

write_title_state() { # <label>; never fails the dispatch
  local dest tmp expires signaled=0
  dest="$(title_state_path)"
  tmp="${dest}.tmp.$$"
  # The extension stops trusting the file after this. A child killed with SIGKILL
  # never reaches the EXIT trap, so the fixed 6h fallback would be too coarse for
  # --timeout values above it. One minute of slack for the final cleanup.
  expires="$(( $(date +%s) + timeout_s + 60 ))"
  # Hold INT/TERM until the file is registered for cleanup. Without a trap, bash
  # runs the EXIT trap without waiting for a running mv, which can then place
  # the file after the cleanup.
  trap 'signaled=1' INT TERM
  # The subshell ignores both signals, so status 0 means exactly "we placed dest".
  # noclobber: never clobber a file or symlink someone else placed at the temp
  # path, and remove the temp file only when this run created it.
  if (
    trap '' INT TERM
    set -C
    # noclobber only refuses regular files: opening a FIFO would block here with
    # the signals ignored, and a device would accept the write.
    [[ ! -e "$tmp" && ! -L "$tmp" ]] || exit 1
    exec 3>"$tmp" || exit 1
    if printf '%s\n%s\n%s\n%s\n' "$skill" "$1" "$expires" "$role" >&3 && exec 3>&- && mv -f "$tmp" "$dest"; then
      exit 0
    fi
    rm -f "$tmp"
    exit 1
  ) 2>/dev/null; then
    title_state="$dest"
  else
    title_state=""
    printf 'dispatch: warning: cannot write title state %s (continuing without it)\n' "$dest" >&2
  fi
  # Replace the trap instead of resetting it: a signal that arrives here is kept.
  trap finish_signaled INT TERM
  if [[ "$signaled" -eq 1 ]]; then
    exit 143
  fi
}

model_label="$(model_display_label)"

if [[ "$dry_run" -eq 1 ]]; then
  printf 'role=%s\n' "$role"
  printf 'cfg_role=%s\n' "$cfg_role"
  printf 'skill_dir=%s\n' "$skill_dir"
  printf 'cwd=%s\n' "$cwd"
  printf 'title=%s\n' "$title"
  printf 'provider=%s\n' "$provider"
  printf 'model=%s\n' "$model"
  printf 'thinking=%s\n' "$thinking"
  printf 'timeout=%s\n' "$timeout_s"
  if [[ "$keep_tmp" -eq 1 ]]; then
    printf 'tmp_dir=%s\n' "$tmp_dir"
  fi
  for a in ${args[@]+"${args[@]}"}; do
    printf 'arg=%s\n' "$a"
  done
  exit 0
fi

if [[ "$async" -eq 1 ]]; then
  # The outer call only prepares <out_dir> and starts a detached run of this
  # same script with the resolved arguments. The run writes its own title
  # state, stdout, stderr, and status. The outer call removes its temp dir.
  if [[ -z "$out_dir" ]]; then
    out_dir="$(mktemp -d "${TMPDIR:-/tmp}/ichy-mode-async.XXXXXX")"
  else
    mkdir -p "$out_dir" || { echo "dispatch: cannot create --out-dir: $out_dir" >&2; exit 2; }
  fi
  out_dir="$(cd "$out_dir" && pwd -P)"
  run_id="$(basename "$out_dir")"
  run_id="${run_id//[^A-Za-z0-9._-]/_}"
  rm -f "$out_dir/status"
  printf '%s\n' "$task" >"$out_dir/task.md"
  cp "${BASH_SOURCE[0]}" "$out_dir/dispatch-run.sh"
  inner_args=("$role" --task-file "$out_dir/task.md" --cwd "$cwd" --timeout "$timeout_s")
  if [[ -n "$title" ]]; then inner_args+=(--title "$title"); fi
  if [[ -n "$label" ]]; then inner_args+=(--label "$label"); fi
  if [[ "$verbose" -eq 1 ]]; then inner_args+=(--verbose); fi
  (
    trap - EXIT
    ec=0
    ICHY_DISPATCH_SNAPSHOT=1 ICHY_DISPATCH_SCRIPT_DIR="$script_dir" \
      ICHY_DISPATCH_ASYNC_INNER=1 ICHY_MODE_RUN_ID="$run_id" \
      bash "$out_dir/dispatch-run.sh" "${inner_args[@]}" \
      >"$out_dir/stdout" 2>"$out_dir/stderr" </dev/null || ec=$?
    printf '%s\n' "$ec" >"$out_dir/status.tmp" && mv -f "$out_dir/status.tmp" "$out_dir/status"
  ) </dev/null >/dev/null 2>&1 &
  printf 'dispatch-async: %s\n' "$out_dir"
  exit 0
fi

# Run records (run-record.sh): one row per child, started before the child runs
# and finished with its status. A failure adds one warning line on stderr;
# stdout and the exit status do not change.
run_record_id=""
record_run_start() {
  local rr="$script_dir/run-record.sh" step out rc=0
  local -a slug_args=()
  run_record_id=""
  [[ "${ICHY_RUN_RECORD:-1}" != "0" && -f "$rr" ]] || return 0
  step="${ICHY_RUN_STEP:-$role}"
  if [[ -n "${ICHY_RUN_SLUG:-}" ]]; then
    slug_args=(--slug "$ICHY_RUN_SLUG")
  elif [[ -n "$title" ]]; then
    slug_args=(--title "$title")
  fi
  out="$(bash "$rr" start --step "$step" --client pi --cwd "$cwd" \
    ${slug_args[@]+"${slug_args[@]}"} --provider "$provider" --model "$model" \
    --effort "$thinking" 2>/dev/null)" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    printf 'dispatch: warning: cannot record run\n' >&2
    return 0
  fi
  if [[ "$out" =~ ^[0-9a-f]{32}$ ]]; then
    run_record_id="$out"
  fi
  return 0
}
record_run_finish() { # <outcome> <exit-status>
  local id="$run_record_id"
  run_record_id=""
  [[ -n "$id" ]] || return 0
  bash "$script_dir/run-record.sh" finish --id "$id" --outcome "$1" --exit "$2" --cwd "$cwd" \
    >/dev/null 2>&1 || printf 'dispatch: warning: cannot record run\n' >&2
  return 0
}

write_title_state "$model_label"
record_run_start
printf 'dispatch: model %s %s %s\n' "$role" "$skill" "$model_label" >&2

if [[ "$verbose" -eq 1 ]]; then
  printf 'dispatch: %s (cwd=%s, timeout=%ss)\n' "$role" "$cwd" "$timeout_s" >&2
  printf 'dispatch: argv:' >&2
  for a in ${args[@]+"${args[@]}"}; do
    printf ' %q' "$a" >&2
  done
  printf '\n' >&2
fi

stdout_file="$tmp_dir/stdout"
stderr_file="$tmp_dir/stderr"
marker="$tmp_dir/timed-out"

# Run the child in its own process group when setsid(1) is available, so a
# timeout or parent signal can take its tool subprocesses with it.
use_setsid=0
if command -v setsid >/dev/null 2>&1; then
  use_setsid=1
fi

terminate_child() { # <TERM|KILL>
  if [[ "$use_setsid" -eq 1 ]]; then
    kill "-$1" "-$child" 2>/dev/null && return 0
  fi
  kill "-$1" "$child" 2>/dev/null || true
}

(
  cd "$cwd" || exit 1
  export ICHY_MODE_SUBAGENT=1
  unset ICHY_DISPATCH_SNAPSHOT ICHY_DISPATCH_SCRIPT_DIR ICHY_DISPATCH_SNAPSHOT_PATH ICHY_USAGE_LIMIT_LOG
  export ICHY_RUN_RECORD=0
  unset ICHY_RUN_STEP ICHY_RUN_SLUG
  if [[ "$use_setsid" -eq 1 ]]; then
    exec setsid "$pi_bin" ${args[@]+"${args[@]}"} </dev/null
  fi
  exec "$pi_bin" ${args[@]+"${args[@]}"} </dev/null
) >"$stdout_file" 2>"$stderr_file" &
child=$!

# A parent Ctrl-C/SIGTERM must not leave the child running until --timeout.
watcher=""
on_signal() {
  if [[ -n "$watcher" ]]; then
    kill -TERM "$watcher" 2>/dev/null || true
    wait "$watcher" 2>/dev/null || true
  fi
  terminate_child TERM
  record_run_finish canceled 143
  finish_signaled
}
trap on_signal INT TERM

# The watcher polls instead of one long sleep, so it ends on its own once the
# child is gone. A TERM from the parent can be lost (it may arrive before the
# subshell installs its handlers, or TERM may be ignored on entry); with a
# single `sleep $timeout_s` that kept dispatch waiting for the full timeout.
# The clock is the SECONDS builtin, not `date`: a TERM that kills this subshell
# while `$(date +%s)` runs leaves date writing to a closed pipe, and some date
# implementations then print "write error: Broken pipe" to dispatch's stderr.
(
  deadline=$(( SECONDS + timeout_s ))
  while kill -0 "$child" 2>/dev/null; do
    if [[ "$SECONDS" -ge "$deadline" ]]; then
      break
    fi
    sleep 1
  done
  kill -0 "$child" 2>/dev/null || exit 0
  : >"$marker"
  terminate_child TERM
  n=0
  while kill -0 "$child" 2>/dev/null && [[ "$n" -lt 10 ]]; do
    sleep 0.5
    n=$((n + 1))
  done
  terminate_child KILL
) &
watcher=$!

set +e
wait "$child"
status=$?
set -e

kill -TERM "$watcher" 2>/dev/null || true
wait "$watcher" 2>/dev/null || true

if [[ -f "$marker" ]]; then
  echo "dispatch: $role timed out after ${timeout_s}s" >&2
  status=124
fi

# A usage limit is exit 5 plus the stderr line `dispatch: usage limit`.
# That happens only when the [pi] model list is readable (the restart picks
# from it) and the child stderr matches a terminal pattern. An unset or unreadable list
# keeps the child status. 0 and 124 are never rewritten. Any other child
# status, including 2, 3, 4, and 5, can become 5. Exit 5 without the line
# is the child's own failure, not a usage limit.
# A usage limit wins over an interruption, which is exit 6 plus the stderr line
# `dispatch: provider interrupted (<kind>)` under the same conditions.
usage_limit=0
interrupted_kind=""
subscription_rate_limit=0
if [[ "$status" -ne 0 && "$status" -ne 124 && -s "$stderr_file" ]]; then
  quota_sh="$script_dir/quota-fallback.sh"
  if [[ -f "$quota_sh" ]]; then
    fb="$(config_get pool || true)"
    if [[ -n "$fb" ]]; then
      match_provider="$provider"
      set +e
      match_kind="$(bash "$quota_sh" match --file "$stderr_file" \
        --failed-provider "$match_provider" --emit-kind 2>/dev/null)"
      match_ec=$?
      set -e
      if [[ "$match_ec" -eq 0 ]]; then
        usage_limit=1
        status=5
        if [[ "$match_kind" == "subscription_rate" ]]; then
          subscription_rate_limit=1
        fi
      elif interrupted_kind="$(bash "$quota_sh" interrupted --file "$stderr_file" 2>/dev/null)"; then
        status=6
      else
        interrupted_kind=""
      fi
    fi
  fi
fi

if [[ -s "$stdout_file" ]]; then
  cat "$stdout_file"
fi
if [[ -s "$stderr_file" && ( "$verbose" -eq 1 || "$status" -ne 0 ) ]]; then
  tail -n 20 "$stderr_file" >&2
fi
if [[ ! -s "$stdout_file" && "$status" -eq 0 ]]; then
  echo "dispatch: child produced no output" >&2
fi
if [[ "$usage_limit" -eq 1 ]]; then
  echo "dispatch: usage limit" >&2
  if [[ -n "${ICHY_USAGE_LIMIT_LOG:-}" ]]; then
    log_provider="${provider:--}"
    if [[ -L "$ICHY_USAGE_LIMIT_LOG" || ( -e "$ICHY_USAGE_LIMIT_LOG" && ! -f "$ICHY_USAGE_LIMIT_LOG" ) ]] ||
      ! ( umask 077; printf '%s\t%s\t%s\t%s\n' "$(date +%s)" "$role" "$log_provider" "$match_kind" >>"$ICHY_USAGE_LIMIT_LOG" ) 2>/dev/null; then
      printf 'dispatch: warning: cannot write usage limit log %s\n' "$ICHY_USAGE_LIMIT_LOG" >&2
    fi
  fi
fi
if [[ "$subscription_rate_limit" -eq 1 ]]; then
  echo "dispatch: subscription-rate-limit" >&2
fi
if [[ -n "$interrupted_kind" ]]; then
  printf 'dispatch: provider interrupted (%s)\n' "$interrupted_kind" >&2
fi

run_outcome=fail
if [[ "$status" -eq 0 ]]; then
  run_outcome=ok
elif [[ "$usage_limit" -eq 1 ]]; then
  run_outcome=usage-limit
elif [[ -n "$interrupted_kind" ]]; then
  run_outcome=interrupted
elif [[ "$status" -eq 124 ]]; then
  run_outcome=timeout
fi
record_run_finish "$run_outcome" "$status"
exit "$status"
