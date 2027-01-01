#!/usr/bin/env bash
# Manage the list of models ichy-mode may use, one list per harness.
#
#   ichy-models.sh show [--host pi|cursor|claude]
#   ichy-models.sh path [--host pi|cursor|claude]
#   ichy-models.sh host
#   ichy-models.sh list [--host pi|cursor|claude]
#   ichy-models.sh get <pool|cursor_pool|claude_pool|language|max_effort|zdr|machine_name> [--host H]
#   ichy-models.sh set [--pool LIST] [--cursor-pool LIST] [--claude-pool LIST] [--language ja|en] [--max-effort LEVEL] [--zdr on|off] [--machine-name NAME] [--check] [--host H]
#   ichy-models.sh unset [--host H]
#   ichy-models.sh range <implementer|reviewer|techlead|staff> [--host H]
#   ichy-models.sh validate [--host H]
#   ichy-models.sh candidates [--name N] [--provider P] [--annotate] [--host H]
#   ichy-models.sh menu build [--save <file>]
#   ichy-models.sh menu resolve --answer "<answer>" --from <file>
#   ichy-models.sh menu values <language|max_effort> [--save <file>]
#   ichy-models.sh menu resolve-value --answer "<answer>" --from <file>
#   ichy-models.sh menu models [--save <file>] [--host H]
#   ichy-models.sh menu entries --name N [--save <file>] [--host H]
#   ichy-models.sh menu resolve-list --answer "<answer>" --from <file>
#   ichy-models.sh pdm-baseline <capture [--slug S] [--effort LEVEL]|show>
#
# menu build prints the ichy-setup setting-item list for the detected harness.
# The first line is host=<pi|cursor|claude> (display only, not selectable).
# Each next line is <n> TAB <item> TAB <label>. item is pool, cursor_pool,
# claude_pool, language, max_effort, adr, or machine_name (asked in free form).
# menu resolve reads a list saved with build --save and prints item=<item> TAB label=<label>. A single number
# selects that row. Two or more numbers print multiple and exit 1. Anything
# else prints reprompt and exits 1.
#
# menu values language|max_effort prints numbered value choices. language:
# ja, en, and reset (return to default). max_effort: the eight levels and
# reset (default high). Lines marked with a leading * on the number column
# match the effective current value. menu resolve-value prints value=<word>
# or reset=yes.
#
# menu models and menu entries print the two steps of the model list choice,
# numbered, with * on the rows of the current (stored) list. menu models: the
# first line is kind=models, then every model name of candidates (pi adds the
# providers as a third column), then the row "-", no list. * marks the model
# name of every stored entry, or the "-" row when the list is unset. menu
# entries: the first line is kind=entries, then every real candidate of one
# model name as a list entry (provider/model or slug) and its [family, tags]
# note. * marks the stored entries themselves. Both check the config like get,
# and exit 3, printing and saving nothing, when there is no candidate to show.
# A --save that cannot be written is exit 2 here, so that exit 3 always means
# no candidates.
# menu resolve-list reads either saved list and takes one or more numbers
# separated by a comma, 、, ・, と or a space. It prints one line per number in
# the order of the answer: name=<model name> (repeats kept) or entry=<entry>
# (repeats dropped). The "-" row alone prints none=yes. Any other answer, a
# number out of range, and the "-" row together with other numbers print
# reprompt and exit 1.
#
# One list per harness. The commands name the lists pool (pi: provider/model
# entries), cursor_pool and claude_pool (model slugs), and take and print them
# comma-separated, in LC_ALL=C order (set sorts them), concrete values only
# (inherit is not an entry). An empty or missing list means every child
# inherits the PdM (parent) model. Roles have no settings: a child's role only
# picks its strength range, and the PdM picks one entry per launch.
#
# list prints the list of the selected harness on one line (exit 1 when unset).
# get prints one list. get pool and list on pi drop the entries
# `pi --list-models` does not list (order kept); without pi or with a failing
# they print the stored list as is. When ZDR is on (pistack.zdr in the config,
# on unless the stored value is off), commandcode models known not to support
# ZDR are also dropped from list, get pool and candidates (the stored list is
# never rewritten; without pi the stored list still drops them). A list with no
# entry left is unset. The model of a pi entry is everything after the first /,
# so an @ is part of the model id. set writes lists; an empty value deletes the
# list. --check looks up every --pool entry in `pi --list-models` (exit 3
# without pi) and refuses commandcode ZDR-unsupported entries when ZDR is on.
# unset deletes the list of the selected harness.
# language is one key for every harness: pistack.language, ja or en. Unset means
# ja. get language prints the effective value (ja or en). A stored value other
# than ja or en is exit 2. set --language writes it; an empty value deletes the
# key. unset does not touch language.
# max_effort is one key for every harness: pistack.max_effort, one of off none
# minimal low medium high xhigh max. Unset means high. get max_effort prints
# the effective value. A stored value other than those eight words is exit 2.
# set --max-effort writes it; an empty value deletes the key. unset does not
# touch max_effort.
# zdr is one key for every harness: pistack.zdr, on or off. Unset means on. get zdr
# prints the effective value. A stored value other than on or off is exit 2.
# set --zdr writes it; an empty value deletes the key. unset does not touch zdr.
# The value only tells this script whether to drop the ZDR-unsupported
# commandcode models; the environment variables and the pi settings.json are
# not read.
# machine_name is the host name (the machine, not the harness) that claims,
# locks, and run records use, one key for every harness: pistack.machine-name.
# It is 1 to 63 ASCII letters, digits, ., _ and -, starting with a letter or a
# digit. Unset means the OS name (hostname). get machine_name prints the name in
# use; an invalid stored value is exit 2. set --machine-name writes it; an empty
# value deletes the key. The name it replaces is kept in the multi-valued key
# pistack.old-machine-name, so locks taken under that name are still seen. unset
# touches neither key. The value is read by ichy-cleanup/scripts/claim.sh, the
# reader the locks use, whatever the format version is.
#
# Config: ${ICHY_SETUP_CONFIG} if set, else
#         ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
#         Format v2 is a git config file: pistack.version is 2, and each list is
#         the multi-valued key pi.model (pool), cursor.model (cursor_pool) or
#         claude.model (claude_pool), one entry per value, in file order:
#           [pistack]
#           	version = 2
#           	language = ja
#           [pi]
#           	model = provider/model-a
#           	model = provider/model-b
#         git parses and edits the file; include.path is not followed, and the
#         git settings around the call do not matter.
#         - A file with neither format is the old format, v0. It is never read
#           as a list and never converted. Read commands, set and unset warn
#           once on stderr and treat the list as unset, validate fails (exit 2),
#           set replaces the file with a fresh v2 file holding only the given
#           lists, and unset leaves it unchanged. The old split files
#           (models-pi.conf / models-cursor.conf) are ignored entirely.
#         - Any other version (including the old v1 format with a version=1
#           line before the first section) is unsupported: reads warn and see
#           no list, set/unset refuse (exit 2), validate fails (exit 2).
#         - A git config syntax error is not an unset list: every command that
#           reads the file exits 2 with the path and writes nothing.
#         - A read error, including an I/O error in the middle of the file, is
#           never EOF: read commands and validate exit 2 with the path, and
#           set/unset exit 2 without writing. validate exits 0 only for
#           a missing config or a valid one.
#         - A config path that exists but is not a regular file is refused.
#         - write commands replace the file through a temporary file and one
#           mv. Comments and unrelated lines stay in place. No lock.
#         - No read command ever replaces or deletes a file.
#
# Harness detection: ICHY_SETUP_HOST, then PI_* env (pi), then CLAUDECODE
# (claude), then Cursor env (cursor).
#
# pdm-baseline capture records the start model and effort. The effort is
# --effort when given; else pi: PI_REASONING_LEVEL, cursor: the slug suffix,
# claude: CLAUDE_CODE_EFFORT_LEVEL. Without one of them effort= is empty (the
# model name is never read for it).
#
# range <role> prints min=, max=, baseline=, baseline_effort=, source=
# (snapshot or none), and apply= (yes or no). The range is fixed: reviewer and
# techlead are same..stronger, implementer and staff are weaker..same
# (weaker < same < stronger, relative to the PdM model). The baseline is the
# ichy-mode start snapshot (pdm-baseline capture). range reads no stored value.
# When the snapshot has no concrete model, baseline=none and apply=no: the range is not applied. The
# script holds no strength table: the PdM labels each entry.
#
# candidates on pi reads `pi --list-models` (line 1 is the header) and
# prints model names, not invented ids. One name is one line, with the providers
# that offer it on that same line. --provider prints that provider's real model
# ids. --name prints each real candidate as provider and model id. --annotate
# adds a third column to --name: the family of the id (lowercased, the last
# path segment, a leading ~ and claude- removed, . turned into -, and the
# :fast/:slow/:free/:tee and @<n>k suffixes taken out) plus those suffixes.
# A missing pi, or a failing `pi --list-models`, exits 3.
#
# candidates on Cursor and Claude Code reads the slugs of `--list-models` from
# ${ICHY_CURSOR_AGENT} (else agent, else cursor-agent on PATH) or
# ${ICHY_CLAUDE} (else claude on PATH). It drops blank lines, the
# "Available models" line and "Tip:" lines; the slug is the text before the
# first space. It prints one model name per line, without providers. --name
# prints the real slugs of one name. --annotate adds a second column: the slug
# without a leading cursor-, a trailing -fast and a trailing effort word, with
# . turned into -, plus the removed words. --provider exits 2 there. A missing
# or failing command, or one that lists no slug, exits 3 and prints nothing.
# A leading cursor- is removed before the model name rule below.
#
# The model name is the model id with a leading ~ removed, the segment after the
# last /, lowercased, and cut at the first @ or :. The name is the first
# hyphen-separated piece, unless that piece is "claude" and the next piece
# contains a letter, in which case the next piece is the name. A trailing
# numeric suffix (digits and dots) is removed only while the remainder still
# has at least three letters.
#
# Exit: 0 ok / 1 unset (get, list) or an unresolved menu answer / 2 usage or validation error, unsupported
#       format or unreadable config (validate), or a write that failed
#       (nothing is written) /
#       3 prerequisite missing (pi for --check; the list CLI for candidates
#       and the menu lists built from it; git to read a v2 file or to write one)
set -euo pipefail

ROLES="implementer reviewer techlead staff"
LIST_FIELDS="pool cursor_pool claude_pool"
LANGUAGES="ja en"
HOSTS="pi cursor claude"
THINKING_LEVELS="off none minimal low medium high xhigh max"
# A value that means "inherit the parent session". Never a list entry.
INHERIT="inherit"
FORMAT_VERSION=2
WRITE_LANGUAGE_SET=0
WRITE_LANGUAGE_VAL=""
WRITE_MAX_EFFORT_SET=0
WRITE_MAX_EFFORT_VAL=""
WRITE_ZDR_SET=0
WRITE_ZDR_VAL=""
WRITE_MACHINE_NAME_SET=0
WRITE_MACHINE_NAME_VAL=""
ZDR_VALUES="on off"
# Stands for a newline in the records of parse_git_config. No entry may hold it.
US=$'\037'
NL=$'\n'
UTF8_BOM=$'\357\273\277'
# Filled by save_stdout. Assignment keeps trailing blank lines that $(...) drops.
SAVED_TEXT=""

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die() {
  printf 'ichy-models: %s\n' "$*" >&2
  exit 2
}

detect_host() {
  if [[ -n "${ICHY_SETUP_HOST:-}" ]]; then
    printf '%s\n' "$ICHY_SETUP_HOST"
    return 0
  fi
  if [[ -n "${PI_CODING_AGENT:-}${PI_SESSION_ID:-}${PI_MODEL:-}" ]]; then
    printf 'pi\n'
    return 0
  fi
  if [[ -n "${CLAUDECODE:-}" ]]; then
    printf 'claude\n'
    return 0
  fi
  case "${TERM_PROGRAM:-}" in
    [Cc]ursor*) printf 'cursor\n'; return 0 ;;
  esac
  if [[ -n "${CURSOR_TRACE_ID:-}${CURSOR_AGENT:-}${CURSOR_SESSION_ID:-}" ]]; then
    printf 'cursor\n'
    return 0
  fi
  printf 'pi\n'
}

is_host() {
  case " $HOSTS " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

count_entries() { # <list>
  if [[ -z "$1" ]]; then
    printf '0\n'
  else
    printf '%s\n' "$1" | awk -F, '{ print NF }'
  fi
}

show_list() { # <host> <label>
  local host="$1" label="$2" field value entries=""
  field="$(field_of_host "$host")"
  # The dot keeps an empty entry apart from no entry.
  if [[ "$CONFIG_FORMAT" == v2 ]]; then
    entries="$(v2_entries "$field" && printf .)" || entries=""
  fi
  printf '\n[%s] %s（%s）\n' "$host" "$field" "$label"
  if [[ -z "$entries" ]]; then
    printf '  -（未設定。サブエージェントは PdM のモデルを継承する）\n'
    return 0
  fi
  printf '%s' "${entries%.}" | awk -v us="$US" '{ gsub(us, "\\n"); printf "  %d. %s\n", NR, $0 }'
}

cmd_show() {
  local file h
  config_readable_or_die
  file="$CONFIG_FILE"
  printf 'harness: %s (detected; override with --host or ICHY_SETUP_HOST)\n' "$HOST"
  printf 'config: %s\n' "$file"
  show_language
  show_max_effort
  show_zdr
  show_machine_name
  case "$CONFIG_STATE" in
    missing) printf 'status: missing (every child inherits the PdM model)\n' ;;
    ok)
      case "$CONFIG_FORMAT" in
        v2) printf 'status: found\n' ;;
        v0) printf 'status: unsupported format v0 (%s)\n' "$REBUILD_HINT" ;;
        *) printf 'status: unsupported format version %s (%s)\n' "$CONFIG_VERSION" "$VERSION_HINT" ;;
      esac
      ;;
  esac
  show_list "$HOST" 'このハーネスで使う一覧'
  for h in $HOSTS; do
    [[ "$h" != "$HOST" ]] || continue
    show_list "$h" 'このハーネスでは使わない'
  done
  show_strength_section
}

cmd_list() {
  local field value
  [[ $# -eq 0 ]] || die "unknown option: $1"
  field="$(field_of_host "$HOST")"
  config_readable_or_die
  v2_list_valid_or_die "$field"
  if [[ "$field" == "pool" ]] && read_value pool >/dev/null; then read_model_list || true; fi
  value="$(resolve_list "$field")" || exit 1
  [[ -n "$value" ]] || exit 1
  # The trimmed entries: callers split on commas and match whole entries.
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value"
}

show_language() {
  local value stored invalid=0
  if value="$(stored_language)"; then
    while IFS= read -r stored; do
      if ! is_language "$stored"; then
        printf 'language: %s (invalid)\n' "$stored"
        invalid=1
      fi
    done < <(stored_language_values)
    if [[ $invalid -eq 0 ]]; then
      printf 'language: %s\n' "$value"
    fi
  else
    printf 'language: ja (default; unset)\n'
  fi
}

show_max_effort() {
  local value
  if value="$(stored_max_effort)"; then
    if is_max_effort "$value"; then
      printf 'max_effort: %s\n' "$value"
    else
      printf 'max_effort: %s (invalid)\n' "$value"
    fi
  else
    printf 'max_effort: high (default; unset)\n'
  fi
}

show_zdr() {
  local value stored invalid=0
  if value="$(stored_zdr)"; then
    while IFS= read -r stored; do
      if ! is_zdr "$stored"; then
        printf 'zdr: %s (invalid)\n' "$stored"
        invalid=1
      fi
    done < <(stored_zdr_values)
    if [[ $invalid -eq 0 ]]; then
      printf 'zdr: %s\n' "$value"
    fi
  else
    printf 'zdr: on (default; unset)\n'
  fi
}

show_machine_name() {
  local old
  parse_machine_name || true
  if [[ "$CLAIM_PARSED_BAD_NAME_SET" -eq 1 ]]; then
    printf 'machine_name: %s (invalid)\n' "$CLAIM_PARSED_BAD_NAME"
  elif [[ -n "$CLAIM_PARSED_NAME" ]]; then
    printf 'machine_name: %s (shown as %s/%s)\n' "$CLAIM_PARSED_NAME" "$CLAIM_PARSED_NAME" "$HOST"
  else
    claim_os_host
    printf 'machine_name: %s (default; unset)\n' "$CLAIM_OS_HOST"
  fi
  old="${CLAIM_PARSED_OLD//"$NL"/, }"
  if [[ "$CLAIM_PARSED_BAD_OLD_SET" -eq 1 ]]; then
    old="${old:+$old, }$CLAIM_PARSED_BAD_OLD (invalid)"
  fi
  [[ -z "$old" ]] || printf 'old machine names: %s\n' "$old"
}

cmd_get_machine_name() {
  config_readable_or_die
  if ! parse_machine_name; then
    die "invalid machine_name in $CONFIG_FILE: $CLAIM_PARSED_ERROR"
  fi
  claim_os_host
  [[ -n "$CLAIM_PARSED_NAME$CLAIM_OS_HOST" ]] || exit 1
  printf '%s\n' "${CLAIM_PARSED_NAME:-$CLAIM_OS_HOST}"
}

cmd_get() {
  local field value
  [[ $# -ge 1 ]] || die "get needs a field ($LIST_FIELDS language max_effort zdr machine_name)"
  field="$1"
  shift
  [[ $# -eq 0 ]] || die "unknown option: $1"
  if is_role "$field"; then
    die "roles have no settings (the model list is one per harness; use: get $LIST_FIELDS)"
  fi
  if [[ "$field" == language ]]; then
    cmd_get_language
    return
  fi
  if [[ "$field" == max_effort ]]; then
    cmd_get_max_effort
    return
  fi
  if [[ "$field" == zdr ]]; then
    cmd_get_zdr
    return
  fi
  if [[ "$field" == machine_name ]]; then
    cmd_get_machine_name
    return
  fi
  is_list_field "$field" || die "unknown field: $field (expected: $LIST_FIELDS language max_effort zdr machine_name)"
  config_readable_or_die
  v2_list_valid_or_die "$field"
  if [[ "$field" == "pool" ]] && read_value pool >/dev/null; then read_model_list || true; fi
  value="$(resolve_list "$field")" || exit 1
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value"
}

cmd_get_language() {
  local value stored
  config_readable_or_die
  if [[ "$CONFIG_STATE" != ok || "$CONFIG_FORMAT" != v2 ]]; then
    printf 'ja\n'
    return 0
  fi
  if ! value="$(stored_language)"; then
    printf 'ja\n'
    return 0
  fi
  while IFS= read -r stored; do
    if ! is_language "$stored"; then
      printf 'ichy-models: invalid language: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
      exit 2
    fi
  done < <(stored_language_values)
  if is_language "$value"; then
    printf '%s\n' "$value"
    return 0
  fi
  printf 'ichy-models: invalid language: %s in %s\n' "$value" "$CONFIG_FILE" >&2
  exit 2
}

cmd_get_max_effort() {
  local value stored
  config_readable_or_die
  if [[ "$CONFIG_STATE" != ok || "$CONFIG_FORMAT" != v2 ]]; then
    printf 'high\n'
    return 0
  fi
  if ! value="$(stored_max_effort)"; then
    printf 'high\n'
    return 0
  fi
  while IFS= read -r stored; do
    if ! is_max_effort "$stored"; then
      printf 'ichy-models: invalid max_effort: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
      exit 2
    fi
  done < <(stored_max_effort_values)
  if is_max_effort "$value"; then
    printf '%s\n' "$value"
    return 0
  fi
  printf 'ichy-models: invalid max_effort: %s in %s\n' "$value" "$CONFIG_FILE" >&2
  exit 2
}

cmd_get_zdr() {
  local value stored
  config_readable_or_die
  if [[ "$CONFIG_STATE" != ok || "$CONFIG_FORMAT" != v2 ]]; then
    printf 'on\n'
    return 0
  fi
  if ! value="$(stored_zdr)"; then
    printf 'on\n'
    return 0
  fi
  while IFS= read -r stored; do
    if ! is_zdr "$stored"; then
      printf 'ichy-models: invalid zdr: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
      exit 2
    fi
  done < <(stored_zdr_values)
  if is_zdr "$value"; then
    printf '%s\n' "$value"
    return 0
  fi
  printf 'ichy-models: invalid zdr: %s in %s\n' "$value" "$CONFIG_FILE" >&2
  exit 2
}

cmd_set() {
  local pl_set=0 pl_val="" cp_set=0 cp_val="" clp_set=0 clp_val="" check=0
  local lang_set=0 lang_val=""
  local max_effort_set=0 max_effort_val=""
  local zdr_set=0 zdr_val=""
  local machine_set=0 machine_val="" machine_before="" machine_changed=0
  local pl="" cp="" clp=""
  if [[ $# -ge 1 && "$1" != -* ]]; then
    if is_role "$1"; then
      die "roles have no settings (set the one list per harness: --pool / --cursor-pool / --claude-pool)"
    fi
    die "unexpected argument: $1"
  fi
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --pool)
        [[ $# -ge 2 ]] || die "--pool needs a value"
        pl_val="$2"; pl_set=1; shift 2 ;;
      --pool=*)
        pl_val="${1#*=}"; pl_set=1; shift ;;
      --cursor-pool)
        [[ $# -ge 2 ]] || die "--cursor-pool needs a value"
        cp_val="$2"; cp_set=1; shift 2 ;;
      --cursor-pool=*)
        cp_val="${1#*=}"; cp_set=1; shift ;;
      --claude-pool)
        [[ $# -ge 2 ]] || die "--claude-pool needs a value"
        clp_val="$2"; clp_set=1; shift 2 ;;
      --claude-pool=*)
        clp_val="${1#*=}"; clp_set=1; shift ;;
      --language)
        [[ $# -ge 2 ]] || die "--language needs a value"
        lang_val="$2"; lang_set=1; shift 2 ;;
      --language=*)
        lang_val="${1#*=}"; lang_set=1; shift ;;
      --max-effort)
        [[ $# -ge 2 ]] || die "--max-effort needs a value"
        max_effort_val="$2"; max_effort_set=1; shift 2 ;;
      --max-effort=*)
        max_effort_val="${1#*=}"; max_effort_set=1; shift ;;
      --zdr)
        [[ $# -ge 2 ]] || die "--zdr needs a value"
        zdr_val="$2"; zdr_set=1; shift 2 ;;
      --zdr=*)
        zdr_val="${1#*=}"; zdr_set=1; shift ;;
      --machine-name)
        [[ $# -ge 2 ]] || die "--machine-name needs a value"
        machine_val="$2"; machine_set=1; shift 2 ;;
      --machine-name=*)
        machine_val="${1#*=}"; machine_set=1; shift ;;
      --check)
        check=1; shift ;;
      --provider | --provider=* | --model | --model=* | --thinking | --thinking=* | \
        --effort | --effort=* | --cursor-model | --cursor-model=* | --claude-model | \
        --claude-model=* | --fallback | --fallback=* | --strength-min | --strength-min=* | \
        --strength-max | --strength-max=* | --inherit)
        die "${1%%=*} is retired: the model list is one per harness (use --pool / --cursor-pool / --claude-pool)"
        ;;
      -h | --help)
        usage; exit 0 ;;
      *)
        die "unknown option: $1" ;;
    esac
  done
  [[ $pl_set -eq 1 || $cp_set -eq 1 || $clp_set -eq 1 || $lang_set -eq 1 || $max_effort_set -eq 1 ||
    $zdr_set -eq 1 || $machine_set -eq 1 ]] ||
    die "nothing to set (use --pool / --cursor-pool / --claude-pool / --language / --max-effort / --zdr / --machine-name)"
  if [[ $lang_set -eq 1 && -n "$lang_val" ]] && ! is_language "$lang_val"; then
    die "invalid language: $lang_val; nothing was written"
  fi
  if [[ $max_effort_set -eq 1 && -n "$max_effort_val" ]] && ! is_max_effort "$max_effort_val"; then
    die "invalid max_effort: $max_effort_val; nothing was written"
  fi
  if [[ $zdr_set -eq 1 && -n "$zdr_val" ]] && ! is_zdr "$zdr_val"; then
    die "invalid zdr: $zdr_val; nothing was written"
  fi
  if [[ $machine_set -eq 1 ]]; then
    load_claim_lib
    if [[ -n "$machine_val" ]] && ! claim_machine_name_ok "$machine_val"; then
      die "invalid machine_name: $machine_val (1 to 63 of A-Z a-z 0-9 . _ -, starting with a letter or a digit); nothing was written"
    fi
  fi
  if [[ $pl_set -eq 1 && -n "$pl_val" ]]; then
    pl="$(normalize_pool "$pl_val")" || die "invalid pool: $pl_val"
    pl="$(sort_list "$(dedupe_list "$pl")")"
  fi
  if [[ $cp_set -eq 1 && -n "$cp_val" ]]; then
    cp="$(normalize_slug_list "$cp_val")" || die "invalid cursor pool: $cp_val"
    cp="$(sort_list "$(dedupe_list "$cp")")"
  fi
  if [[ $clp_set -eq 1 && -n "$clp_val" ]]; then
    clp="$(normalize_slug_list "$clp_val")" || die "invalid claude pool: $clp_val"
    clp="$(sort_list "$(dedupe_list "$clp")")"
  fi
  # --check judges ZDR by the value this set writes, else by the stored one.
  if [[ $zdr_set -eq 1 ]]; then
    if [[ "$zdr_val" == off ]]; then ZDR_STATE=off; else ZDR_STATE=on; fi
  fi
  if [[ $check -eq 1 ]]; then
    [[ -n "$pl" ]] || die "--check needs a non-empty --pool (slug lists cannot be checked)"
    check_pool_entries "$pl"
  fi
  local -a writes=()
  if [[ $pl_set -eq 1 ]]; then writes+=(pool "$pl"); fi
  if [[ $cp_set -eq 1 ]]; then writes+=(cursor_pool "$cp"); fi
  if [[ $clp_set -eq 1 ]]; then writes+=(claude_pool "$clp"); fi
  WRITE_LANGUAGE_SET=$lang_set
  WRITE_LANGUAGE_VAL="$lang_val"
  WRITE_MAX_EFFORT_SET=$max_effort_set
  WRITE_MAX_EFFORT_VAL="$max_effort_val"
  WRITE_ZDR_SET=$zdr_set
  WRITE_ZDR_VAL="$zdr_val"
  WRITE_MACHINE_NAME_SET=$machine_set
  WRITE_MACHINE_NAME_VAL="$machine_val"
  if [[ $machine_set -eq 1 ]]; then
    claim_os_host
    parse_machine_name || true
    if [[ "$CLAIM_PARSED_BAD_NAME_SET" -eq 0 ]]; then
      machine_before="${CLAIM_PARSED_NAME:-$CLAIM_OS_HOST}"
      [[ "$CLAIM_PARSED_NAME" == "$machine_val" ]] || machine_changed=1
    else
      machine_before="(invalid)"
      machine_changed=1
    fi
  fi
  if [[ ${#writes[@]} -gt 0 ]]; then
    write_lists "${writes[@]}"
  else
    write_lists
  fi
  WRITE_LANGUAGE_SET=0
  WRITE_LANGUAGE_VAL=""
  WRITE_MAX_EFFORT_SET=0
  WRITE_MAX_EFFORT_VAL=""
  WRITE_ZDR_SET=0
  WRITE_ZDR_VAL=""
  WRITE_MACHINE_NAME_SET=0
  WRITE_MACHINE_NAME_VAL=""
  if [[ $machine_changed -eq 1 ]]; then
    printf 'ichy-models: machine name changed: %s -> %s; change it only while no pistack session is running on this host\n' \
      "$machine_before" "${machine_val:-$CLAIM_OS_HOST}" >&2
  fi
  load_config
  printf 'updated: pool=%s cursor_pool=%s claude_pool=%s\n' \
    "$(read_value pool || printf -- -)" "$(read_value cursor_pool || printf -- -)" \
    "$(read_value claude_pool || printf -- -)"
}

cmd_unset() {
  local file field
  if [[ $# -ge 1 ]]; then
    if is_role "$1"; then
      die "roles have no settings (unset clears the list of the selected harness)"
    fi
    die "unexpected argument: $1"
  fi
  config_readable_or_die "; nothing was written"
  file="$CONFIG_FILE"
  if [[ "$CONFIG_STATE" == missing || "$CONFIG_FORMAT" == v0 ]]; then
    printf 'no settings: %s\n' "$file"
    return 0
  fi
  field="$(field_of_host "$HOST")"
  write_lists "$field" ""
  printf 'cleared %s: %s\n' "$field" "$file"
}

# The locks read the file without git, so a name git reads differently (a line
# continued with a backslash) is an error too.
validate_machine_name() {
  if parse_machine_name; then
    if [[ "$(git_machine_names pistack.machine-name)" != "$CLAIM_PARSED_NAME" ||
      "$(git_machine_names pistack.old-machine-name)" != "$CLAIM_PARSED_OLD" ]]; then
      printf 'invalid machine_name: git reads other values than the locks do; check the lines around machine-name\n' >&2
      return 1
    fi
    return 0
  fi
  if [[ "$CLAIM_PARSED_BAD_NAME_SET" -eq 1 ]]; then
    printf 'invalid machine_name: %s\n' "$CLAIM_PARSED_BAD_NAME" >&2
  fi
  if [[ "$CLAIM_PARSED_BAD_OLD_SET" -eq 1 ]]; then
    printf 'invalid old machine_name: %s\n' "$CLAIM_PARSED_BAD_OLD" >&2
  fi
  return 1
}

validate_file() { # <file>
  local file field value bad errors=0
  file="$1"
  case "$CONFIG_STATE" in
    missing)
      printf 'no config: %s\n' "$file"
      return 0
      ;;
    notfile)
      printf 'not a regular file (not read; %s): %s\n' "$REBUILD_HINT" "$file" >&2
      return 2
      ;;
    error)
      printf 'cannot read %s\n' "$file" >&2
      return 2
      ;;
    syntax)
      printf 'cannot parse %s: %s\n' "$file" "$CONFIG_ERROR" >&2
      return 2
      ;;
    nogit) die_no_git ;;
  esac
  if [[ "$CONFIG_FORMAT" == v0 ]]; then
    printf 'unsupported format v0 (not read; %s): %s\n' "$REBUILD_HINT" "$file" >&2
    return 2
  fi
  if [[ "$CONFIG_FORMAT" == unsupported ]]; then
    printf 'unsupported format version %s (not read; %s): %s\n' \
      "$CONFIG_VERSION" "$VERSION_HINT" "$file" >&2
    return 2
  fi
  for field in $LIST_FIELDS; do
    if [[ "$CONFIG_FORMAT" == v2 ]]; then
      bad="$(v2_invalid_entries "$field" && printf .)"
      bad="${bad%.}"
      while [[ -n "$bad" ]]; do
        printf 'invalid %s: %s\n' "$field" "${bad%%"$NL"*}" >&2
        bad="${bad#*"$NL"}"
        errors=$((errors + 1))
      done
      continue
    fi
    value="$(read_value "$field" || true)"
    if [[ -n "$value" ]] && ! normalize_list "$field" "$value" >/dev/null; then
      printf 'invalid %s: %s\n' "$field" "$value" >&2
      errors=$((errors + 1))
    fi
  done
  if [[ "$CONFIG_FORMAT" == v2 ]]; then
    if stored_language >/dev/null; then
      while IFS= read -r value; do
        if ! is_language "$value"; then
          printf 'invalid language: %s\n' "$value" >&2
          errors=$((errors + 1))
        fi
      done < <(stored_language_values)
    fi
    if stored_max_effort >/dev/null; then
      while IFS= read -r value; do
        if ! is_max_effort "$value"; then
          printf 'invalid max_effort: %s\n' "$value" >&2
          errors=$((errors + 1))
        fi
      done < <(stored_max_effort_values)
    fi
    if stored_zdr >/dev/null; then
      while IFS= read -r value; do
        if ! is_zdr "$value"; then
          printf 'invalid zdr: %s\n' "$value" >&2
          errors=$((errors + 1))
        fi
      done < <(stored_zdr_values)
    fi
    validate_machine_name || errors=$((errors + 1))
  fi
  [[ $errors -eq 0 ]] || return 2
  printf 'ok: %s\n' "$file"
}

cmd_validate() {
  validate_file "$CONFIG_FILE"
}

LIB_DIR="$(dirname "${BASH_SOURCE[0]}")"
source "$LIB_DIR/models-config-lib.sh"
source "$LIB_DIR/models-list-lib.sh"
source "$LIB_DIR/models-candidates-lib.sh"
source "$LIB_DIR/models-baseline-lib.sh"
source "$LIB_DIR/models-menu-lib.sh"

# --host <pi|cursor|claude> may appear anywhere; it only overrides detection.
HOST_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --host)
      [[ $# -ge 2 ]] || die "--host needs a value (pi|cursor|claude)"
      ICHY_SETUP_HOST="$2"
      shift 2
      ;;
    --host=*)
      ICHY_SETUP_HOST="${1#*=}"
      shift
      ;;
    *)
      HOST_ARGS+=("$1")
      shift
      ;;
  esac
done
set --
if [[ ${#HOST_ARGS[@]} -gt 0 ]]; then set -- "${HOST_ARGS[@]}"; fi

HOST="$(detect_host)"
is_host "$HOST" || die "unknown harness: $HOST (expected: $HOSTS)"

cmd="${1:-}"
if [[ $# -gt 0 ]]; then shift; fi
# Commands that read the config load it here, in the main shell, so it is read
# once and the format warning is printed once. validate reports the format
# itself.
case "$cmd" in
  validate) WARN_ON_LOAD=0 ;;
esac
case "$cmd" in
  # candidates reads pistack.zdr for the pi exclusion, so it pulls like the
  # other readers; the pull notice goes to stderr and stdout is unchanged.
  show | list | get | set | unset | candidates)
    cloud_models_conf_pull
    load_config
    ;;
  validate) load_config ;;
esac
case "$cmd" in
  show) cmd_show ;;
  path) config_file_path ;;
  host) printf '%s\n' "$HOST" ;;
  list) cmd_list "$@" ;;
  get) cmd_get "$@" ;;
  set) cmd_set "$@" ;;
  unset) cmd_unset "$@" ;;
  range) cmd_range "$@" ;;
  pdm-baseline) cmd_pdm_baseline "$@" ;;
  validate) cmd_validate ;;
  convert) die "convert is retired: format v1 is not supported (move the file aside and $REBUILD_HINT)" ;;
  migrate) die "migrate is retired: format v0 is not converted ($REBUILD_HINT)" ;;
  candidates) cmd_candidates "$@" ;;
  menu)
    sub="${1:-}"
    case "$sub" in
      values | models | entries)
        cloud_models_conf_pull
        load_config
        ;;
    esac
    cmd_menu "$@"
    ;;
  launch) die "launch is retired: roles have no settings (use list)" ;;
  -h | --help)
    usage
    exit 0
    ;;
  "")
    usage
    exit 2
    ;;
  *)
    die "unknown command: $cmd"
    ;;
esac
