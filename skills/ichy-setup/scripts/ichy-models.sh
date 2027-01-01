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

# Cursor Cloud: models.conf is persisted in the user store; start pulls on boot.
cloud_models_conf_script() {
  if [[ -n "${ICHY_CLOUD_MODELS_SYNC:-}" ]]; then
    printf '%s\n' "$ICHY_CLOUD_MODELS_SYNC"
    return 0
  fi
  local repo_root script
  repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
  script="$repo_root/scripts/cloud-models-conf.sh"
  if [[ -f "$script" ]]; then
    printf '%s\n' "$script"
  fi
}

cloud_models_conf_pull() {
  # Tests pin ICHY_SETUP_CONFIG; do not overwrite their temp file from the user store.
  [[ "${ICHY_CLOUD_MODELS_PULL:-1}" == 1 ]] || return 0
  [[ -z "${ICHY_SETUP_CONFIG:-}" ]] || return 0
  local script
  script="$(cloud_models_conf_script || true)"
  [[ -n "$script" ]] || return 0
  bash "$script" pull
}

cloud_models_conf_push() {
  [[ "${ICHY_CLOUD_MODELS_PUSH:-1}" == 1 ]] || return 0
  [[ -z "${ICHY_SETUP_CONFIG:-}" ]] || return 0
  local script
  script="$(cloud_models_conf_script || true)"
  [[ -n "$script" ]] || return 0
  bash "$script" push
}

config_dir() {
  if [[ -n "${ICHY_SETUP_CONFIG_DIR:-}" ]]; then
    printf '%s\n' "$ICHY_SETUP_CONFIG_DIR"
  elif [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
    printf '%s/pistack\n' "$XDG_CONFIG_HOME"
  else
    printf '%s/.config/pistack\n' "$HOME"
  fi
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

# The config path and loaded content, resolved once per process. The main
# shell loads the config before a command runs, so warnings print once.
# Resolving or reading the config never writes.
CONFIG_FILE=""
CONFIG_CONTENT=""
CONFIG_STATE="" # "", missing, ok, error, notfile, syntax, nogit
CONFIG_FORMAT="" # v0, v2 or unsupported; set when the state is ok
CONFIG_VERSION="" # the version as written (missing and invalid included)
CONFIG_RECORDS="" # v2: the parse_git_config output
CONFIG_ERROR="" # syntax: what git said
WARN_ON_LOAD=1
REBUILD_HINT="rebuild the list with ichy-setup"
# set and unset refuse an unsupported version, so rebuilding alone cannot work.
VERSION_HINT="set version = 2 under [pistack], or move the file aside and $REBUILD_HINT"
config_file_path() {
  if [[ -n "$CONFIG_FILE" ]]; then
    printf '%s\n' "$CONFIG_FILE"
    return 0
  fi
  if [[ -n "${ICHY_SETUP_CONFIG:-}" ]]; then
    printf '%s\n' "$ICHY_SETUP_CONFIG"
  else
    printf '%s\n' "$(config_dir)/models.conf"
  fi
}

# A config path that exists must be a regular file. mv onto a directory moves
# the new file into it and succeeds, so the write would look done.
check_config_target() { # <file> <what is left undone>
  if [[ -e "$1" && ! -f "$1" ]]; then
    die "$1 is not a regular file; $2"
  fi
}

# git config apart from everything around it: the current repository, the user
# and system settings, and the settings passed through the environment.
git_config() { # <args...>
  env -u GIT_CONFIG -u GIT_CONFIG_COUNT -u GIT_CONFIG_PARAMETERS LC_ALL=C \
    GIT_DIR=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git config "$@"
}

have_git() {
  command -v git >/dev/null 2>&1
}

die_no_git() {
  printf 'ichy-models: git not found\n' >&2
  exit 3
}

# Print one record per line: <key>US<value>, or <key> for a key without a value.
# A newline inside a value becomes US. git gets the text on stdin: with a path
# it reports an unreadable file as an unset key. Reading stdin follows
# include.path unless --no-includes is given (a path does not). On a syntax
# error git still prints the values before it, so use the output only when this
# succeeds.
parse_git_config() { # <contents>
  printf '%s\n' "$1" | git_config --no-includes -f - -z --list 2>/dev/null | LC_ALL=C tr '\n\000' '\037\n'
}

git_config_error() { # <contents>; the first line git prints about them
  printf '%s\n' "$1" | { git_config --no-includes -f - -z --list 2>&1 >/dev/null || true; } | sed -n 1p
}

# Whether the text must be read as a git config file although its version may be
# missing or its syntax broken. Such a file is never v0: set discards v0.
has_pistack_section() { # <contents>
  local line
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ ! "$line" =~ ^[[:space:]]*\[[Pp][Ii][Ss][Tt][Aa][Cc][Kk] ]] || return 0
  done <<<"${1#"$UTF8_BOM"}"
  return 1
}

has_model_key() { # <contents>
  local line
  local re='^[[:space:]]*(\[[^]]*\][[:space:]]*)?[Mm][Oo][Dd][Ee][Ll][[:space:]]*(=.*)?$'
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ ! "$line" =~ $re ]] || return 0
  done <<<"${1#"$UTF8_BOM"}"
  return 1
}

# git config rejects '_' in a key, so pistack.max_effort is renamed to a
# valid key before git parses the file, and its records are renamed back.
# Every other key still goes through git unchanged.
is_pistack_header() { # <line>
  [[ "$1" =~ ^[[:space:]]*\[[Pp][Ii][Ss][Tt][Aa][Cc][Kk]\][[:space:]]*([#;].*)?$ ]]
}

is_section_header() { # <line>
  [[ "$1" =~ ^[[:space:]]*\[[^]]*\][[:space:]]*([#;].*)?$ ]]
}

rename_max_effort_key() { # <contents>
  local line in_pistack=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if is_section_header "$line"; then
      in_pistack=0
      is_pistack_header "$line" && in_pistack=1
      printf '%s\n' "$line"
      continue
    fi
    if [[ $in_pistack -eq 1 && "$line" =~ ^([[:space:]]*)[Mm][Aa][Xx]_[Ee][Ff][Ff][Oo][Rr][Tt]([[:space:]]*=.*)$ ]]; then
      line="${BASH_REMATCH[1]}max-effort${BASH_REMATCH[2]}"
    fi
    printf '%s\n' "$line"
  done <<<"$1"
}

max_effort_line_value() { # <line>; prints the value when the line is the key
  local line="$1" key value
  [[ "$line" =~ ^[[:space:]]*[Mm][Aa][Xx]_[Ee][Ff][Ff][Oo][Rr][Tt][[:space:]]*=(.*)$ ]] || return 1
  value="${BASH_REMATCH[1]}"
  value="${value#"${value%%[![:space:]]*}"}"
  value="${value%"${value##*[![:space:]]}"}"
  printf '%s\n' "$value"
}

strip_max_effort() { # <contents>
  local line in_pistack=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if is_section_header "$line"; then
      in_pistack=0
      is_pistack_header "$line" && in_pistack=1
      printf '%s\n' "$line"
      continue
    fi
    if [[ $in_pistack -eq 1 ]] && max_effort_line_value "$line" >/dev/null; then
      continue
    fi
    printf '%s\n' "$line"
  done <<<"$1"
}

rename_max_effort_records() { # <records>
  local rec
  [[ -n "$1" ]] || return 0
  while IFS= read -r rec || [[ -n "$rec" ]]; do
    case "$rec" in
      pistack.max-effort | pistack.max-effort"$US"*)
        rec="pistack.max_effort${rec#pistack.max-effort}" ;;
    esac
    printf '%s\n' "$rec"
  done <<<"$1"
}

# Capture stdout into SAVED_TEXT, keeping trailing blank lines. Only the last
# newline is dropped, matching load_config.
save_stdout() { # <command> [<arg>...]
  local out
  out="$("$@" && printf .)" || return 1
  out="${out%.}"
  SAVED_TEXT="${out%"$NL"}"
}

save_file() { # <file>
  save_stdout cat -- "$1"
}

# Set CONFIG_FORMAT and CONFIG_VERSION, and for a git config file
# CONFIG_RECORDS. A file git cannot parse changes CONFIG_STATE.
classify_config() { # <contents>
  local rec count=0 renamed
  CONFIG_RECORDS=""
  if ! has_pistack_section "$1"; then
    if CONFIG_VERSION="$(version_of_contents "$1")"; then
      CONFIG_FORMAT=unsupported
      return 0
    fi
    if ! has_model_key "$1"; then
      CONFIG_FORMAT=v0
      return 0
    fi
  fi
  if ! have_git; then
    CONFIG_STATE=nogit
    return 0
  fi
  renamed="$(rename_max_effort_key "$1")"
  if ! CONFIG_RECORDS="$(parse_git_config "$renamed")"; then
    CONFIG_STATE=syntax
    CONFIG_ERROR="$(git_config_error "$renamed")"
    return 0
  fi
  CONFIG_RECORDS="$(rename_max_effort_records "$CONFIG_RECORDS")"
  CONFIG_VERSION=missing
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.version ]] || continue
    count=$((count + 1))
    CONFIG_VERSION="$(record_value "$rec")"
  done <<<"$CONFIG_RECORDS"
  if [[ $count -gt 1 ]]; then CONFIG_VERSION=invalid; fi
  CONFIG_FORMAT=unsupported
  if [[ $count -eq 1 && "$CONFIG_VERSION" == "$FORMAT_VERSION" ]]; then CONFIG_FORMAT=v2; fi
}

record_value() { # <record>; nothing for a key without a value
  case "$1" in
    *"$US"*) printf '%s\n' "${1#*"$US"}" ;;
  esac
}

# The version of a file that is not git config: the value of the version= line
# before the first section, invalid when it repeats.
version_of_contents() { # <contents>; fails when there is no such line
  local line v="" count=0 in_section=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\[(pi|cursor|claude)\][[:space:]]*$ ]]; then
      in_section=1
      continue
    fi
    if [[ "$in_section" -eq 0 && "$line" == version=* ]]; then
      v="${line#version=}"
      count=$((count + 1))
    fi
  done <<<"$1"
  [[ $count -gt 0 ]] || return 1
  if [[ $count -eq 1 ]]; then
    printf '%s\n' "$v"
  else
    printf 'invalid\n'
  fi
}

warn_unsupported_version() {
  if [[ "$CONFIG_FORMAT" == v0 ]]; then
    printf 'ichy-models: %s has old format v0; it is not read (%s)\n' "$CONFIG_FILE" "$REBUILD_HINT" >&2
  else
    printf 'ichy-models: %s has unsupported format version %s; it is not read (%s)\n' \
      "$CONFIG_FILE" "$CONFIG_VERSION" "$VERSION_HINT" >&2
  fi
}

# Read the whole file in one operation whose exit status reports I/O success.
# A read error, including a failure in the middle of the file, is never EOF and
# never becomes an empty config.
load_config() {
  local file
  if [[ -n "$CONFIG_STATE" ]]; then
    return 0
  fi
  file="$(config_file_path)"
  CONFIG_FILE="$file"
  if [[ ! -e "$file" && ! -L "$file" ]]; then
    CONFIG_STATE="missing"
  elif [[ ! -f "$file" ]]; then
    CONFIG_STATE="notfile"
  elif ! CONFIG_CONTENT="$(cat -- "$file" 2>/dev/null && printf .)"; then
    CONFIG_STATE="error"
  else
    # The dot keeps the blank lines at the end. Only the last newline goes.
    CONFIG_CONTENT="${CONFIG_CONTENT%.}"
    CONFIG_CONTENT="${CONFIG_CONTENT%"$NL"}"
    CONFIG_STATE="ok"
    classify_config "$CONFIG_CONTENT"
  fi
  if [[ "$WARN_ON_LOAD" -eq 1 && "$CONFIG_STATE" == "ok" ]]; then
    case "$CONFIG_FORMAT" in
      v0 | unsupported) warn_unsupported_version ;;
    esac
  fi
}

config_readable_or_die() { # [<suffix>]; the suffix says what is left undone
  load_config
  case "$CONFIG_STATE" in
    missing | ok) ;;
    notfile) die "$CONFIG_FILE is not a regular file${1:-}" ;;
    syntax) die "cannot parse $CONFIG_FILE: $CONFIG_ERROR${1:-}" ;;
    nogit) die_no_git ;;
    *) die "cannot read $CONFIG_FILE${1:-}" ;;
  esac
}

is_role() {
  case " $ROLES " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

is_list_field() {
  case " $LIST_FIELDS " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

is_language() { # <value>; ja or en, exactly
  case " $LANGUAGES " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

# All stored pistack.language values, one per line. A key without a value is an
# empty line, so validate and show report it. Fails when the key is absent.
stored_language_values() {
  local rec found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.language ]] || continue
    found=1
    if [[ "$rec" == *"$US"* ]]; then record_value "$rec"; else printf '\n'; fi
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
}

# Stored pistack.language, or empty when the key is absent. Last value wins.
stored_language() {
  local rec value="" found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.language ]] || continue
    found=1
    value="$(record_value "$rec")"
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
  printf '%s\n' "$value"
}

# Effective language: ja unless the stored value is en. Invalid stored values
# are not rewritten here; get language reports them.
effective_language() {
  local value
  if value="$(stored_language)" && [[ "$value" == en ]]; then
    printf 'en\n'
  else
    printf 'ja\n'
  fi
}

is_max_effort() { # <value>; one word of THINKING_LEVELS, exactly
  is_thinking "$1"
}

# All stored pistack.max_effort values, one per line. Fails when the key is absent.
stored_max_effort_values() {
  local rec found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.max_effort ]] || continue
    found=1
    record_value "$rec"
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
}

# Stored pistack.max_effort, or empty when the key is absent. Last value wins.
stored_max_effort() {
  local rec value="" found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.max_effort ]] || continue
    found=1
    value="$(record_value "$rec")"
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
  printf '%s\n' "$value"
}

# Effective max_effort: high unless the stored value is one of the eight levels.
# Invalid stored values are not rewritten here; get max_effort reports them.
effective_max_effort() {
  local value
  if value="$(stored_max_effort)" && is_max_effort "$value"; then
    printf '%s\n' "$value"
  else
    printf 'high\n'
  fi
}

is_zdr() { # <value>; on or off, exactly
  case " $ZDR_VALUES " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

# All stored pistack.zdr values, one per line. A key without a value is an
# empty line, so validate and show report it. Fails when the key is absent.
stored_zdr_values() {
  local rec found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.zdr ]] || continue
    found=1
    if [[ "$rec" == *"$US"* ]]; then record_value "$rec"; else printf '\n'; fi
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
}

# Stored pistack.zdr, or empty when the key is absent. Last value wins.
stored_zdr() {
  local rec value="" found=0
  [[ "$CONFIG_FORMAT" == v2 ]] || return 1
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == pistack.zdr ]] || continue
    found=1
    value="$(record_value "$rec")"
  done <<<"$CONFIG_RECORDS"
  [[ $found -eq 1 ]] || return 1
  printf '%s\n' "$value"
}

# Effective zdr: on unless every stored value is on or off and the last one
# is off. A key without a value and an invalid value among duplicates count as
# invalid. Invalid stored values are not rewritten here; get zdr reports them.
effective_zdr() {
  local value stored
  if ! value="$(stored_zdr)"; then
    value=""
  fi
  [[ "$value" == off ]] || {
    printf 'on\n'
    return 0
  }
  while IFS= read -r stored; do
    is_zdr "$stored" || {
      printf 'on\n'
      return 0
    }
  done < <(stored_zdr_values)
  printf 'off\n'
}

# claim.sh decides the host name. It is loaded only for machine_name, so the
# other commands work from a copy of this script alone.
CLAIM_LIB_LOADED=0
load_claim_lib() {
  local lib
  [[ "$CLAIM_LIB_LOADED" -eq 0 ]] || return 0
  lib="$(dirname "${BASH_SOURCE[0]}")/../../ichy-cleanup/scripts/claim.sh"
  [[ -f "$lib" && -r "$lib" ]] || die "cannot read $lib"
  # shellcheck source=../../ichy-cleanup/scripts/claim.sh
  source "$lib"
  CLAIM_LIB_LOADED=1
}

# Sets the CLAIM_PARSED_* variables of claim.sh from the loaded config. Fails
# when a stored value is invalid.
parse_machine_name() {
  local content=""
  load_claim_lib
  [[ "$CONFIG_STATE" != ok ]] || content="$CONFIG_CONTENT"
  claim_parse_machine_name "$content"
}

# The values git reads for a key, one per line, repeats dropped.
git_machine_names() { # <key>
  local rec value out=""
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == "$1" ]] || continue
    value="$(record_value "$rec")"
    claim_list_has "$out" "$value" || out="${out:+$out$NL}$value"
  done <<<"$CONFIG_RECORDS"
  printf '%s\n' "$out"
}

is_thinking() { # <level>; one word of THINKING_LEVELS, exactly
  local level
  for level in $THINKING_LEVELS; do
    [[ "$1" == "$level" ]] && return 0
  done
  return 1
}

is_inherit() { # <value>
  [[ "$1" == "$INHERIT" ]]
}

# The fixed strength range of a child role, relative to the PdM model.
strength_default() { # <role> <min|max>
  case "$1:$2" in
    reviewer:min | techlead:min) printf 'same\n' ;;
    reviewer:max | techlead:max) printf 'stronger\n' ;;
    implementer:min | staff:min) printf 'weaker\n' ;;
    implementer:max | staff:max) printf 'same\n' ;;
    *) return 1 ;;
  esac
}

section_of_field() { # <field>
  case "$1" in
    cursor_pool) printf 'cursor\n' ;;
    claude_pool) printf 'claude\n' ;;
    *) printf 'pi\n' ;;
  esac
}

key_of_field() { # <field>; the git config key of the list
  printf '%s.model\n' "$(section_of_field "$1")"
}

field_of_host() { # <host>
  case "$1" in
    cursor) printf 'cursor_pool\n' ;;
    claude) printf 'claude_pool\n' ;;
    *) printf 'pool\n' ;;
  esac
}

# Values come from a shell-like file but are never sourced. Restrict them to a
# safe token set so a hand-edited config cannot smuggle in an argv option.
# A leading - stays out. ~ is allowed: `pi --list-models` lists real ids such as
# ~z-ai/glm-flash-latest, and a candidate must be storable.
check_token() { # <value>
  case "$1" in
    -* | *[!A-Za-z0-9._:/@+~-]*) return 1 ;;
  esac
  return 0
}

valid_token() { # <label> <value>
  check_token "$2" || die "$1 has invalid characters: $2"
}

# One list element. The readers and set share these rules.
# A pi entry is provider/model: both parts are non-empty check_token values
# other than inherit. A slug is one check_token value other than inherit.
valid_pool_entry() { # <entry>
  local p m
  [[ "$1" == */* ]] || return 1
  p="${1%%/*}"
  m="${1#*/}"
  [[ -n "$p" && -n "$m" ]] || return 1
  [[ "$p" != "$INHERIT" && "$m" != "$INHERIT" ]] || return 1
  check_token "$p" && check_token "$m"
}

valid_slug_entry() { # <slug>
  [[ -n "$1" && "$1" != "$INHERIT" ]] || return 1
  check_token "$1"
}

# pool is provider/model, comma-separated, in order. The provider is the part
# before the first /, and the model is everything after it: an @ is part of the
# model id, never an effort. Spaces around commas are accepted. An empty piece,
# an entry without a provider or model part, and inherit are invalid.
normalize_pool() { # <value>; prints the canonical list or returns 1
  local raw="$1" rest entry out=""
  rest="$raw"
  while true; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
      # A comma with nothing after it is an empty trailing piece.
      [[ -n "${rest//[[:space:]]/}" ]] || return 1
    else
      rest=""
    fi
    while [[ "$entry" == [[:space:]]* ]]; do
      entry="${entry#?}"
    done
    while [[ "$entry" == *[[:space:]] ]]; do
      entry="${entry%?}"
    done
    valid_pool_entry "$entry" || return 1
    if [[ -n "$out" ]]; then
      out="$out,$entry"
    else
      out="$entry"
    fi
    [[ -n "$rest" ]] || break
  done
  printf '%s\n' "$out"
}

# cursor_pool / claude_pool: comma-separated model slugs, in order. Each piece
# is one check_token value other than inherit; no empty pieces; spaces only
# around commas are dropped.
normalize_slug_list() { # <value>; prints the canonical list or returns 1
  local raw="$1" piece out="" rest
  rest="$raw"
  while true; do
    piece="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
    else
      rest=""
    fi
    piece="$(printf '%s' "$piece" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    valid_slug_entry "$piece" || return 1
    if [[ -n "$out" ]]; then out="$out,$piece"; else out="$piece"; fi
    [[ -n "$rest" ]] || break
  done
  printf '%s\n' "$out"
}

normalize_list() { # <field> <value>
  if [[ "$1" == "pool" ]]; then
    normalize_pool "$2"
  else
    normalize_slug_list "$2"
  fi
}

# Drop entries that repeat an earlier one (the first stays).
dedupe_list() { # <list>
  printf '%s\n' "$1" | awk -F, '{
    out = ""
    for (i = 1; i <= NF; i++) {
      if ($i in seen) continue
      seen[$i] = 1
      out = (out == "") ? $i : out "," $i
    }
    print out
  }'
}

# Sort the entries by their bytes (LC_ALL=C), so the stored order does not
# depend on the locale. Entries hold no comma or space (check_token). Call it
# only on a non-empty list.
sort_list() { # <list>
  printf '%s\n' "$1" | tr ',' '\n' | LC_ALL=C sort | paste -sd, -
}

# commandcode models documented as not supporting ZDR (model ids after the
# provider prefix). ZDR is on unless pistack.zdr in the config is off; the
# environment and the pi settings.json are not read.
ZDR_UNSUPPORTED_COMMANDCODE="typesafe/jev typesafe/jev-1.14.0 claude-fable-5 claude-fable-5-1"
ZDR_STATE=""
zdr_enabled() {
  if [[ -z "$ZDR_STATE" ]]; then
    ZDR_STATE="$(effective_zdr)"
  fi
  [[ "$ZDR_STATE" == on ]]
}

zdr_unsupported_entry() { # <provider/model>
  local provider model id
  [[ "$1" == */* ]] || return 1
  provider="${1%%/*}"
  model="${1#*/}"
  [[ "$provider" == "commandcode" ]] || return 1
  for id in $ZDR_UNSUPPORTED_COMMANDCODE; do
    [[ "$model" == "$id" ]] && return 0
  done
  return 1
}

zdr_filter_pool() { # <pool>; drops ZDR-unsupported commandcode entries when ZDR is on
  local rest="$1" out="" entry
  if ! zdr_enabled; then
    printf '%s\n' "$rest"
    return 0
  fi
  while [[ -n "$rest" ]]; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then rest="${rest#*,}"; else rest=""; fi
    if ! zdr_unsupported_entry "$entry"; then
      out="${out:+$out,}$entry"
    fi
  done
  [[ -n "$out" ]] || return 1
  printf '%s\n' "$out"
}

zdr_filter_model_list() { # <pi --list-models output>
  if ! zdr_enabled; then
    printf '%s\n' "$1"
    return 0
  fi
  printf '%s\n' "$1" | awk -v unsupported="$ZDR_UNSUPPORTED_COMMANDCODE" '
    BEGIN {
      n = split(unsupported, ids, " ")
      for (i = 1; i <= n; i++) bad[ids[i]] = 1
    }
    NR == 1 { print; next }
    $1 == "commandcode" && ($2 in bad) { next }
    { print }
  '
}

# The pi model list, read once per process. Fails when pi is missing or
# `pi --list-models` fails: the pool cannot be checked then.
MODEL_LIST=""
MODEL_LIST_STATE="" # "", ok, or none
read_model_list() {
  local pi_bin
  if [[ -z "$MODEL_LIST_STATE" ]]; then
    MODEL_LIST_STATE=none
    pi_bin="${ICHY_PI:-pi}"
    if command -v "$pi_bin" >/dev/null 2>&1 &&
      MODEL_LIST="$("$pi_bin" --list-models 2>/dev/null)"; then
      MODEL_LIST_STATE=ok
    fi
  fi
  [[ "$MODEL_LIST_STATE" == ok ]]
}

# The pool entries pi lists, in the stored order. Without a model list the
# stored pool is printed as is (ZDR-unsupported commandcode entries still
# drop when ZDR is on). Fails when no entry is left.
usable_pool() { # <pool>
  local out
  if ! read_model_list; then
    zdr_filter_pool "$1"
    return
  fi
  out="$(normalize_pool "$1")" || return 1
  out="$(printf '%s\n' "$MODEL_LIST" | awk -v pool="$out" '
    NR > 1 { have[$1 "/" $2] = 1 }
    END {
      n = split(pool, e, ",")
      out = ""
      for (i = 1; i <= n; i++) {
        if (e[i] in have) out = (out == "" ? e[i] : out "," e[i])
      }
      if (out == "") exit 1
      print out
    }
  ')" || return 1
  zdr_filter_pool "$out"
}

# v2: the stored entries, one per line, unchecked. A key without a value and an
# empty value print an empty line; a newline inside a value is US.
v2_entries() { # <field>; fails when the list has no entry
  local key rec found=1
  key="$(key_of_field "$1")"
  while IFS= read -r rec; do
    [[ "${rec%%"$US"*}" == "$key" ]] || continue
    found=0
    case "$rec" in
      *"$US"*) printf '%s\n' "${rec#*"$US"}" ;;
      *) printf '\n' ;;
    esac
  done <<<"$CONFIG_RECORDS"
  return "$found"
}

valid_entry() { # <field> <entry>
  if [[ "$1" == "pool" ]]; then
    valid_pool_entry "$2"
  else
    valid_slug_entry "$2"
  fi
}

# v2 values are checked one by one: once they are joined, one value a/b,c/d
# looks like two entries. Prints each invalid entry on one line.
v2_invalid_entries() { # <field>
  local entries entry newline='\n'
  entries="$(v2_entries "$1" && printf .)" || return 0
  entries="${entries%.}"
  while [[ -n "$entries" ]]; do
    entry="${entries%%"$NL"*}"
    entries="${entries#*"$NL"}"
    valid_entry "$1" "$entry" || printf '%s\n' "${entry//"$US"/$newline}"
  done
}

# get and list never print a v2 list with an invalid entry.
v2_list_valid_or_die() { # <field>
  local bad
  [[ "$CONFIG_FORMAT" == v2 ]] || return 0
  # The dot keeps an empty entry apart from no output.
  bad="$(v2_invalid_entries "$1" && printf .)"
  [[ "$bad" == . ]] || die "invalid $1: ${bad%%"$NL"*}"
}

read_value() { # <field>; fails when unset/empty or the format is not read
  local value
  config_readable_or_die
  [[ "$CONFIG_STATE" == "ok" ]] || return 1
  case "$CONFIG_FORMAT" in
    v2) value="$(v2_entries "$1" | tr '\n' ',')" || return 1 ;;
    *) return 1 ;;
  esac
  printf '%s\n' "${value%,}"
}

# The list as callers use it: pi drops unlisted entries; an invalid stored
# list is printed as is so the caller reports it.
resolve_list() { # <field>
  local value
  value="$(read_value "$1")" || return 1
  if [[ "$1" == "pool" ]] && check_pool_value "$value"; then
    usable_pool "$value"
    return
  fi
  printf '%s\n' "$value"
}

check_pool_value() { # <value>
  normalize_pool "$1" >/dev/null
}

# The temporary file next to the config. git edits it through <file>.lock. Both
# are gone when the script ends, whatever ended it.
TMP_CONFIG=""
remove_tmp_config() {
  [[ -z "$TMP_CONFIG" ]] || rm -f -- "$TMP_CONFIG" "$TMP_CONFIG.lock"
}

create_tmp_config() { # <config file>
  local dir
  dir="$(dirname "$1")"
  mkdir -p -- "$dir" || die "cannot create $dir; nothing was written"
  trap remove_tmp_config EXIT
  if ! TMP_CONFIG="$(mktemp "$dir/.models.conf.XXXXXX")"; then
    die "cannot create a temporary file next to $1; nothing was written"
  fi
}

replace_config() { # <config file>
  if ! mv -- "$TMP_CONFIG" "$1"; then
    die "cannot replace $1; nothing was written"
  fi
  TMP_CONFIG=""
  # Drop the cached read so callers see the new content.
  CONFIG_STATE=""
  CONFIG_CONTENT=""
  CONFIG_FORMAT=""
  CONFIG_VERSION=""
  CONFIG_RECORDS=""
  cloud_models_conf_push
}

# Replace one list in a v2 file; an empty list removes it. The first entry
# replaces the old ones in place, and the others follow it.
write_list() { # <file> <field> <list>
  local key entry rest="$3" option=--replace-all ec=0
  key="$(key_of_field "$2")"
  if [[ -z "$rest" ]]; then
    # 5: there was nothing to remove
    git_config -f "$1" --unset-all "$key" || ec=$?
    [[ $ec -eq 0 || $ec -eq 5 ]]
    return
  fi
  while [[ -n "$rest" ]]; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then rest="${rest#*,}"; else rest=""; fi
    git_config -f "$1" "$option" "$key" "$entry" || return 1
    option=--add
  done
}

# Write every given list in one replacement: git edits a temporary file, and
# one mv replaces the config. A missing config or a v0 file starts from a fresh
# v2 file; a v0 file's old content is intentionally discarded. A failure leaves
# the config as it was.
write_lists() { # <field> <list> [<field> <list>...]; an empty list is removed
  local file content
  file="$(config_file_path)"
  config_readable_or_die "; nothing was written"
  check_config_target "$file" "nothing was written"
  if [[ "$CONFIG_STATE" == ok ]]; then
    case "$CONFIG_FORMAT" in
      v0 | v2) ;;
      *) die "unsupported format version $CONFIG_VERSION in $file; nothing was written" ;;
    esac
  fi
  have_git || die_no_git
  create_tmp_config "$file"
  if [[ "$CONFIG_FORMAT" == v2 ]]; then
    save_stdout strip_max_effort "$CONFIG_CONTENT" ||
      die "cannot write a temporary file next to $file; nothing was written"
    content="$SAVED_TEXT"
  else
    content='# ichy-setup: model list per harness and prompt language (managed by ichy-models.sh).'
    content="$content"$'\n[pistack]\n\tversion = '"$FORMAT_VERSION"
  fi
  printf '%s\n' "$content" >"$TMP_CONFIG" ||
    die "cannot write a temporary file next to $file; nothing was written"
  while [[ $# -ge 2 ]]; do
    write_list "$TMP_CONFIG" "$1" "$2" ||
      die "cannot write a temporary file next to $file; nothing was written"
    shift 2
  done
  if [[ "${WRITE_LANGUAGE_SET:-0}" -eq 1 ]]; then
    write_language "$TMP_CONFIG" "$WRITE_LANGUAGE_VAL" ||
      die "cannot write a temporary file next to $file; nothing was written"
  fi
  # git cannot parse the max_effort line, so this runs before that line is
  # put back.
  if [[ "${WRITE_ZDR_SET:-0}" -eq 1 ]]; then
    write_zdr "$TMP_CONFIG" "$WRITE_ZDR_VAL" ||
      die "cannot write a temporary file next to $file; nothing was written"
  fi
  if [[ "${WRITE_MACHINE_NAME_SET:-0}" -eq 1 ]]; then
    write_machine_name "$TMP_CONFIG" "$WRITE_MACHINE_NAME_VAL" ||
      die "cannot write a temporary file next to $file; nothing was written"
  fi
  if [[ "${WRITE_MAX_EFFORT_SET:-0}" -eq 1 ]]; then
    write_max_effort "$TMP_CONFIG" "$WRITE_MAX_EFFORT_VAL" ||
      die "cannot write a temporary file next to $file; nothing was written"
  elif [[ "$CONFIG_FORMAT" == v2 ]]; then
    restore_max_effort "$TMP_CONFIG" ||
      die "cannot write a temporary file next to $file; nothing was written"
  fi
  replace_config "$file"
}

# Set or delete pistack.language. An empty value deletes the key (exit 5: it
# was already absent). --replace-all / --unset-all collapse duplicate keys.
write_language() { # <file> <ja|en|empty>
  local ec=0
  if [[ -z "$2" ]]; then
    git_config -f "$1" --unset-all pistack.language || ec=$?
    [[ $ec -eq 0 || $ec -eq 5 ]]
    return
  fi
  git_config -f "$1" --replace-all pistack.language "$2"
}

# Set or delete pistack.zdr. An empty value deletes the key (exit 5: it was
# already absent). --replace-all / --unset-all collapse duplicate keys.
write_zdr() { # <file> <on|off|empty>
  local ec=0
  if [[ -z "$2" ]]; then
    git_config -f "$1" --unset-all pistack.zdr || ec=$?
    [[ $ec -eq 0 || $ec -eq 5 ]]
    return
  fi
  git_config -f "$1" --replace-all pistack.zdr "$2"
}

# Set or delete pistack.machine-name, and keep the replaced name in
# pistack.old-machine-name. The result is read back with the reader of claim.sh,
# because git may see a line differently (a line continued with a backslash).
write_machine_name() { # <file> <name|empty>
  local ec=0 name before old=""
  parse_machine_name || true
  before="$CLAIM_PARSED_OLD"
  while IFS= read -r name; do
    [[ -n "$name" && "$name" != "$2" ]] || continue
    claim_list_has "$old" "$name" || old="${old:+$old$NL}$name"
  done <<<"$before$NL$CLAIM_PARSED_VALID"
  if [[ "$old" != "$before" || -n "$CLAIM_PARSED_ERROR" ]]; then
    git_config -f "$1" --unset-all pistack.old-machine-name || ec=$?
    [[ $ec -eq 0 || $ec -eq 5 ]] || return 1
    while IFS= read -r name; do
      [[ -n "$name" ]] || continue
      git_config -f "$1" --add pistack.old-machine-name "$name" || return 1
    done <<<"$old"
  fi
  ec=0
  if [[ -z "$2" ]]; then
    git_config -f "$1" --unset-all pistack.machine-name || ec=$?
    [[ $ec -eq 0 || $ec -eq 5 ]] || return 1
  else
    git_config -f "$1" --replace-all pistack.machine-name "$2" || return 1
  fi
  save_file "$1" || return 1
  if ! claim_parse_machine_name "$SAVED_TEXT" ||
    [[ "$CLAIM_PARSED_NAME" != "$2" || "$CLAIM_PARSED_OLD" != "$old" ]]; then
    die "cannot set machine_name in $CONFIG_FILE: check the lines around machine-name; nothing was written"
  fi
}

# Set or delete pistack.max_effort. git config cannot name a key with '_', so
# this rewrites the [pistack] lines directly. An empty value deletes the key.
write_max_effort() { # <file> <level|empty>
  save_file "$1" || return 1
  save_stdout strip_max_effort "$SAVED_TEXT" || return 1
  if [[ -n "$2" ]]; then
    save_stdout insert_max_effort_line "$SAVED_TEXT" "$2" || return 1
  fi
  printf '%s\n' "$SAVED_TEXT" >"$1"
}

restore_max_effort() { # <file>
  local value
  save_file "$1" || return 1
  save_stdout strip_max_effort "$SAVED_TEXT" || return 1
  while IFS= read -r value; do
    save_stdout insert_max_effort_line "$SAVED_TEXT" "$value" || return 1
  done < <(stored_max_effort_values || true)
  printf '%s\n' "$SAVED_TEXT" >"$1"
}

insert_max_effort_line() { # <contents> <value>
  local line in_pistack=0 inserted=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    if is_section_header "$line"; then
      if [[ $in_pistack -eq 1 && $inserted -eq 0 ]]; then
        printf '\tmax_effort = %s\n' "$2"
        inserted=1
      fi
      in_pistack=0
      is_pistack_header "$line" && in_pistack=1
      printf '%s\n' "$line"
      continue
    fi
    printf '%s\n' "$line"
  done <<<"$1"
  if [[ $inserted -eq 0 ]]; then
    if [[ $in_pistack -eq 0 ]]; then
      printf '[pistack]\n'
    fi
    printf '\tmax_effort = %s\n' "$2"
  fi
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

check_pool_entries() { # <pool>; exits 3 without pi, 2 for an unlisted entry
  local pi_bin list entry rest
  pi_bin="${ICHY_PI:-pi}"
  if ! command -v "$pi_bin" >/dev/null 2>&1; then
    printf 'ichy-models: pi not found for --check (set ICHY_PI)\n' >&2
    exit 3
  fi
  if ! list="$("$pi_bin" --list-models 2>/dev/null)"; then
    printf 'ichy-models: pi --list-models failed\n' >&2
    exit 3
  fi
  rest="$1"
  while [[ -n "$rest" ]]; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then rest="${rest#*,}"; else rest=""; fi
    if ! printf '%s\n' "$list" | awk -v p="${entry%%/*}" -v m="${entry#*/}" '
      NR > 1 && $1 == p && $2 == m { found = 1 }
      END { exit(found ? 0 : 1) }
    '; then
      die "model not found in pi --list-models: $entry"
    fi
    if zdr_enabled && zdr_unsupported_entry "$entry"; then
      die "model not supported with ZDR: $entry; nothing was written"
    fi
  done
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

pdm_baseline_agent_session_key() {
  if [[ -n "${CURSOR_SESSION_ID:-}" ]]; then
    printf '%s' "$CURSOR_SESSION_ID"
    return 0
  fi
  if [[ -n "${PI_SESSION_ID:-}" ]]; then
    printf '%s' "$PI_SESSION_ID"
    return 0
  fi
  printf ''
}

pdm_baseline_repo_root() {
  if [[ -n "${ICHY_PDM_BASELINE_REPO:-}" ]]; then
    printf '%s\n' "$ICHY_PDM_BASELINE_REPO"
    return 0
  fi
  git rev-parse --show-toplevel 2>/dev/null || printf ''
}

pdm_baseline_tmp_root() {
  local tmp_root="${TMPDIR:-/tmp}"
  while [[ "$tmp_root" == */ ]]; do
    tmp_root="${tmp_root%/}"
  done
  [[ -n "$tmp_root" ]] || tmp_root="/tmp"
  printf '%s' "$tmp_root"
}

pdm_baseline_deterministic_snapshot_path() {
  local repo key tmp_root
  repo="$(pdm_baseline_repo_root)"
  [[ -n "$repo" ]] || return 1
  tmp_root="$(pdm_baseline_tmp_root)"
  key="$(pdm_baseline_agent_session_key)"
  if [[ -z "$key" ]]; then
    key="$(printf '%s' "$repo" | tr '/:' '_')"
  else
    key="$(printf '%s/%s' "$repo" "$key" | tr '/:' '_')"
  fi
  printf '%s/pistack-pdm-baseline-%s' "$tmp_root" "$key"
}

# Path for read (show / range). Requires ICHY_MODE_PDM_BASELINE_FILE when there is no agent session id.
pdm_baseline_snapshot_path() {
  if [[ -n "${ICHY_MODE_PDM_BASELINE_FILE:-}" ]]; then
    printf '%s' "$ICHY_MODE_PDM_BASELINE_FILE"
    return 0
  fi
  if [[ -n "$(pdm_baseline_agent_session_key)" ]]; then
    pdm_baseline_deterministic_snapshot_path
    return $?
  fi
  return 1
}

# Path for capture (write). Without session id, allocates a unique file unless ICHY_MODE_PDM_BASELINE_FILE is set.
pdm_baseline_capture_path() {
  local repo prefix path
  if [[ -n "${ICHY_MODE_PDM_BASELINE_FILE:-}" ]]; then
    printf '%s' "$ICHY_MODE_PDM_BASELINE_FILE"
    return 0
  fi
  if [[ -n "$(pdm_baseline_agent_session_key)" ]]; then
    pdm_baseline_deterministic_snapshot_path
    return $?
  fi
  repo="$(pdm_baseline_repo_root)"
  [[ -n "$repo" ]] || return 1
  prefix="$(printf '%s' "$repo" | tr '/:' '_')"
  path="$(mktemp -p "$(pdm_baseline_tmp_root)" "pistack-pdm-baseline-${prefix}.XXXXXX")" || return 1
  printf '%s' "$path"
}

# Read snapshot file. Prints baseline= and effort= lines to stdout.
pdm_baseline_read_file() {
  local path line
  path="$(pdm_baseline_snapshot_path)" || return 1
  [[ -f "$path" ]] || return 1
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      baseline=*|effort=*) printf '%s\n' "$line" ;;
    esac
  done <"$path"
}

pdm_baseline_lookup() {
  pdm_baseline_read_file
}

# At ichy-mode start: read the live PdM model once (not models.conf).
session_pdm_model_for_capture() {
  local p m slug="$1"
  case "$HOST" in
    pi)
      m="${PI_MODEL:-}"
      p="${PI_PROVIDER:-}"
      if [[ -n "$m" ]] && ! is_inherit "$m" && check_token "$m"; then
        if [[ -n "$p" ]] && ! is_inherit "$p" && check_token "$p"; then
          printf '%s/%s' "$p" "$m"
        else
          printf '%s' "$m"
        fi
        return 0
      fi
      ;;
    claude)
      m="${ANTHROPIC_MODEL:-}"
      if [[ -n "$m" ]] && ! is_inherit "$m" && check_token "$m"; then
        printf '%s' "$m"
        return 0
      fi
      ;;
    cursor)
      if [[ -z "$slug" ]]; then
        slug="$(cursor_hook_model)"
      fi
      if [[ -n "$slug" ]] && ! is_inherit "$slug" && check_token "$slug"; then
        printf '%s' "$slug"
        return 0
      fi
      ;;
  esac
  return 1
}

# Cursor: the current model the title hook (hooks/pistack-title.mjs) saved in
# its state file, keyed by the Cursor session id. Prints nothing when the file,
# the id or the model is missing.
cursor_hook_model() {
  local id key file
  id="${CURSOR_SESSION_ID:-}"
  [[ -n "$id" ]] || return 0
  key="$(printf 'cursor-%s' "$id" | tr '/:' '__')"
  file="$(pdm_baseline_tmp_root)/pistack-hook-title-$key"
  [[ -r "$file" ]] || return 0
  sed -n 's/^[^[]*"model":[[:space:]]*"\([^"]*\)".*$/\1/p' "$file" 2>/dev/null | head -n1
}

session_pdm_effort_for_capture() {
  local slug="$1" given="${2:-}" e effort_sh
  if [[ -n "$given" ]]; then
    printf '%s' "$given"
    return 0
  fi
  case "$HOST" in
    pi)
      e="${PI_REASONING_LEVEL:-}"
      if [[ -n "$e" ]] && is_thinking "$e"; then
        printf '%s' "$e"
      fi
      ;;
    cursor)
      [[ -n "$slug" ]] || slug="$(cursor_hook_model)"
      [[ -n "$slug" ]] || return 0
      effort_sh="${ICHY_EFFORT_SLUG_SH:-}"
      if [[ -z "$effort_sh" ]]; then
        effort_sh="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../ichy-mode/scripts" && pwd)/effort-slug.sh"
      fi
      if [[ -x "$effort_sh" ]] || [[ -f "$effort_sh" ]]; then
        e="$(bash "$effort_sh" --show --slug "$slug" 2>/dev/null || true)"
        if [[ -n "$e" ]]; then
          printf '%s' "$e"
        fi
      fi
      ;;
    claude)
      # Claude Code: CLAUDE_CODE_EFFORT_LEVEL when it is set. The model name
      # is not read for it; without it the PdM passes --effort.
      e="${CLAUDE_CODE_EFFORT_LEVEL:-}"
      if [[ -n "$e" ]] && is_thinking "$e"; then
        printf '%s' "$e"
      fi
      ;;
  esac
}

pdm_baseline_capture_to_file() {
  local slug="" given_effort="" baseline effort path tmp
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --slug)
        [[ $# -ge 2 ]] || die "pdm-baseline capture: --slug needs a value"
        slug="$2"; shift 2 ;;
      --effort)
        [[ $# -ge 2 ]] || die "pdm-baseline capture: --effort needs a value"
        given_effort="$2"
        is_thinking "$given_effort" || die "pdm-baseline capture: invalid effort: $given_effort"
        shift 2 ;;
      *) die "pdm-baseline capture: unknown option: $1" ;;
    esac
  done
  if ! path="$(pdm_baseline_capture_path)"; then
    die "pdm-baseline capture: not in a git repository (set ICHY_PDM_BASELINE_REPO)"
  fi
  tmp="${path}.tmp.$$"
  # The start effort is recorded on its own: an unknown model does not drop it.
  if baseline="$(session_pdm_model_for_capture "$slug")"; then
    apply=yes
    effort="$(session_pdm_effort_for_capture "$slug" "$given_effort")"
  else
    apply=no
    baseline=none
    effort="$(session_pdm_effort_for_capture "" "$given_effort")"
  fi
  {
    printf 'baseline=%s\n' "$baseline"
    printf 'effort=%s\n' "${effort:-}"
  } >"$tmp"
  mv -f "$tmp" "$path"
  printf 'baseline=%s\n' "$baseline"
  printf 'effort=%s\n' "${effort:-}"
  printf 'apply=%s\n' "$apply"
  printf 'snapshot=%s\n' "$path"
}

cmd_pdm_baseline() {
  local sub="${1:-}"
  shift || true
  case "$sub" in
    capture)
      if [[ "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
        printf 'pdm-baseline capture: refusing nested capture\n' >&2
        exit 3
      fi
      pdm_baseline_capture_to_file "$@"
      ;;
    show)
      if ! pdm_baseline_lookup >/dev/null 2>&1; then
        printf 'baseline=none\n'
        printf 'effort=\n'
        printf 'apply=no\n'
        return 0
      fi
      pdm_baseline_lookup
      local b
      b="$(pdm_baseline_lookup | sed -n 's/^baseline=//p')"
      if [[ -n "$b" && "$b" != none ]] && check_token "$b" && ! is_inherit "$b"; then
        printf 'apply=yes\n'
      else
        printf 'apply=no\n'
      fi
      ;;
    *)
      die "pdm-baseline needs capture or show"
      ;;
  esac
}

# The baseline for the strength range: ichy-mode start snapshot only.
# Prints "<baseline>\t<source>", or "none\tnone" when there is no snapshot.
strength_baseline() {
  local b lines
  if lines="$(pdm_baseline_read_file 2>/dev/null)"; then
    b="$(printf '%s\n' "$lines" | sed -n 's/^baseline=//p' | head -n1)"
    if [[ -n "$b" && "$b" != none ]] && ! is_inherit "$b" && check_token "$b"; then
      printf '%s\tsnapshot\n' "$b"
    else
      printf 'none\tnone\n'
    fi
    return 0
  fi
  printf 'none\tnone\n'
}

strength_baseline_effort() {
  local e lines
  if lines="$(pdm_baseline_read_file 2>/dev/null)"; then
    e="$(printf '%s\n' "$lines" | sed -n 's/^effort=//p' | head -n1)"
    if [[ -n "$e" ]] && is_thinking "$e"; then
      printf '%s\n' "$e"
    fi
    return 0
  fi
  return 0
}


cmd_range() {
  local role smin smax line baseline source apply beffort
  [[ $# -ge 1 ]] || die "range needs a role (implementer|reviewer|techlead|staff)"
  role="$1"
  shift
  [[ $# -eq 0 ]] || die "unknown option: $1"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  # The range is fixed and reads no stored value.
  smin="$(strength_default "$role" min)"
  smax="$(strength_default "$role" max)"
  line="$(strength_baseline)"
  baseline="${line%%$'\t'*}"
  source="${line#*$'\t'}"
  apply=yes
  [[ "$source" != "none" ]] || apply=no
  beffort="$(strength_baseline_effort || true)"
  printf 'min=%s\nmax=%s\nbaseline=%s\nbaseline_effort=%s\nsource=%s\napply=%s\n' \
    "$smin" "$smax" "$baseline" "${beffort:-}" "$source" "$apply"
}

show_strength_section() {
  local role line beffort
  printf '\nstrength（PdM のモデルを基準にしたサブエージェントの強さの幅。固定。weaker < same < stronger）\n'
  for role in $ROLES; do
    printf '%-12s %s..%s\n' "$role" "$(strength_default "$role" min)" "$(strength_default "$role" max)"
  done
  line="$(strength_baseline)"
  beffort="$(strength_baseline_effort || true)"
  if [[ "${line#*$'\t'}" == "none" ]]; then
    printf '基準: なし（開始時スナップショットが無いので、幅を適用しない）\n'
  elif [[ -n "${beffort:-}" ]]; then
    printf '基準: %s %s (%s)\n' "${line%%$'\t'*}" "$beffort" "${line#*$'\t'}"
  else
    printf '基準: %s (%s)\n' "${line%%$'\t'*}" "${line#*$'\t'}"
  fi
}

# The model name rule of candidates, shared by every host.
AWK_MODEL_NAME='
function model_name(raw,    s, n, i, parts, token, prefix, letters, ch) {
  s = raw
  if (substr(s, 1, 1) == "~") s = substr(s, 2)
  n = split(s, parts, "/")
  s = parts[n]
  s = tolower(s)
  n = index(s, "@")
  i = index(s, ":")
  if (n > 0 && (i == 0 || n < i)) s = substr(s, 1, n - 1)
  else if (i > 0) s = substr(s, 1, i - 1)
  n = split(s, parts, "-")
  if (n < 1 || parts[1] == "") return ""
  token = parts[1]
  if (token == "claude" && n >= 2 && parts[2] ~ /[a-z]/) token = parts[2]
  while (match(token, /[0-9]+(\.[0-9]+)*$/)) {
    prefix = substr(token, 1, RSTART - 1)
    letters = 0
    for (i = 1; i <= length(prefix); i++) {
      ch = substr(prefix, i, 1)
      if (ch >= "a" && ch <= "z") letters++
    }
    if (letters < 3) break
    token = prefix
  }
  return token
}
'

# The slugs a host's list CLI prints, one per line in the CLI's order, without
# duplicates. Exits 3, printing nothing, when the CLI cannot list any.
read_slug_candidates() { # <cursor|claude>
  local bin var list_out line slugs=""
  if [[ "$1" == "cursor" ]]; then
    var="ICHY_CURSOR_AGENT"
    bin="${ICHY_CURSOR_AGENT:-}"
    if [[ -z "$bin" ]]; then
      bin="agent"
      command -v "$bin" >/dev/null 2>&1 || bin="cursor-agent"
    fi
  else
    var="ICHY_CLAUDE"
    bin="${ICHY_CLAUDE:-claude}"
  fi
  if ! command -v "$bin" >/dev/null 2>&1; then
    printf 'ichy-models: %s not found for candidates (set %s)\n' "$bin" "$var" >&2
    exit 3
  fi
  if ! list_out="$("$bin" --list-models 2>/dev/null </dev/null)"; then
    printf 'ichy-models: %s --list-models failed\n' "$bin" >&2
    exit 3
  fi
  # Unicode spaces are matched as UTF-8 bytes, so the locale does not matter.
  while IFS= read -r line; do
    if valid_slug_entry "$line"; then slugs="$slugs$line"$'\n'; fi
  done < <(LC_ALL=C awk '
    {
      gsub(/\302\205|\302\240|\341\232\200|\342\200[\200-\212]|\342\200\250|\342\200\251|\342\200\257|\342\201\237|\343\200\200/, " ")
      gsub(/[\t\r\v\f]/, " ")
      sub(/^ +/, "")
      sub(/ +$/, "")
      if ($0 == "" || $0 == "Available models" || /^Tip:/) next
      sub(/ .*$/, "")
      if (!($0 in seen)) print
      seen[$0] = 1
    }
  ' <<<"$list_out")
  if [[ -z "$slugs" ]]; then
    printf 'ichy-models: %s --list-models listed no models\n' "$bin" >&2
    exit 3
  fi
  printf '%s' "$slugs"
}

slug_candidates() { # <cursor|claude> <lowercased name or empty> <annotate>
  local slugs
  slugs="$(read_slug_candidates "$1")" || exit $?
  LC_ALL=C awk -v want_name="$2" -v annotate="$3" -v levels="$THINKING_LEVELS" "$AWK_MODEL_NAME"'
    function slug_family(s,    n, i, words, tags) {
      if (s ~ /.-fast$/) {
        s = substr(s, 1, length(s) - 5)
        tags = ", fast"
      }
      n = split(levels, words, " ")
      for (i = 1; i <= n; i++) {
        if (s ~ (".-" words[i] "$")) {
          s = substr(s, 1, length(s) - length(words[i]) - 1)
          tags = tags ", " words[i]
          break
        }
      }
      gsub(/\./, "-", s)
      return s tags
    }
    {
      base = $0
      sub(/^cursor-/, "", base)
      name = model_name(base)
      if (name == "") next
      if (want_name == "") print name
      else if (name != want_name) next
      else if (annotate == "1") print $0 "\t" slug_family(base)
      else print $0
    }
  ' <<<"$slugs" | LC_ALL=C sort -u
}

cmd_candidates() {
  local has_provider=0 provider="" name="" name_lc="" annotate=0 pi_bin list_out mode rows
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --provider)
        [[ $# -ge 2 ]] || die "--provider needs a value"
        has_provider=1
        provider="$2"
        shift 2
        ;;
      --provider=*)
        has_provider=1
        provider="${1#*=}"
        shift
        ;;
      --name)
        [[ $# -ge 2 ]] || die "--name needs a value"
        name="$2"
        shift 2
        ;;
      --name=*)
        name="${1#*=}"
        shift
        ;;
      --annotate)
        annotate=1
        shift
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  if [[ "$annotate" == "1" && -z "$name" ]]; then
    die "--annotate needs --name"
  fi
  if [[ -n "$provider" ]]; then valid_token "provider" "$provider"; fi
  if [[ -n "$name" ]]; then
    valid_token "name" "$name"
    name_lc="$(printf '%s' "$name" | tr '[:upper:]' '[:lower:]')"
  fi

  if [[ "$HOST" != "pi" ]]; then
    [[ "$has_provider" == "0" ]] || die "--provider is pi only: $HOST slugs have no provider"
    slug_candidates "$HOST" "$name_lc" "$annotate"
    return
  fi

  pi_bin="${ICHY_PI:-pi}"
  if ! command -v "$pi_bin" >/dev/null 2>&1; then
    printf 'ichy-models: pi not found for candidates (set ICHY_PI)\n' >&2
    exit 3
  fi

  if ! list_out="$("$pi_bin" --list-models 2>/dev/null)"; then
    printf 'ichy-models: pi --list-models failed\n' >&2
    exit 3
  fi
  list_out="$(zdr_filter_model_list "$list_out")"

  if [[ -n "$name_lc" ]]; then
    mode="pairs"
  elif [[ -n "$provider" ]]; then
    mode="ids"
  else
    mode="names"
  fi

  rows="$(awk -v want_name="$name_lc" -v want_prov="$provider" -v mode="$mode" -v annotate="$annotate" "$AWK_MODEL_NAME"'
    function model_family(raw,    s, n, parts, ctx, sp, tags) {
      s = raw
      if (substr(s, 1, 1) == "~") s = substr(s, 2)
      n = split(s, parts, "/")
      s = parts[n]
      s = tolower(s)
      tags = ""
      if (match(s, /:(fast|slow|free|tee)$/)) {
        sp = substr(s, RSTART + 1)
        s = substr(s, 1, RSTART - 1)
      }
      if (match(s, /@[0-9]+[km]$/)) {
        ctx = substr(s, RSTART + 1)
        s = substr(s, 1, RSTART - 1)
      }
      if (ctx != "") tags = ctx
      if (sp != "") tags = (tags == "") ? sp : tags ", " sp
      sub(/^claude-/, "", s)
      gsub(/\./, "-", s)
      return (tags == "") ? s : s ", " tags
    }
    NR == 1 { next }
    NF < 2 { next }
    {
      if (want_prov != "" && $1 != want_prov) next
      if (mode == "ids") { print $2; next }
      name = model_name($2)
      if (name == "") next
      if (want_name != "" && name != want_name) next
      if (mode == "pairs") {
        if (annotate == "1") print $1 "\t" $2 "\t" model_family($2)
        else print $1 "\t" $2
      } else print name "\t" $1
    }
  ' <<<"$list_out")"
  [[ -n "$rows" ]] || return 0

  if [[ "$mode" == "ids" ]]; then
    printf '%s\n' "$rows" | LC_ALL=C sort -u
  elif [[ "$mode" == "pairs" ]]; then
    printf '%s\n' "$rows" | LC_ALL=C sort -u -t $'\t' -k1,1 -k2,2
  else
    printf '%s\n' "$rows" | LC_ALL=C sort -u -t $'\t' -k1,1 -k2,2 | awk -F '\t' '
      $1 != prev {
        if (prev != "") print prev "\t" list
        prev = $1
        list = $2
        next
      }
      { list = list "," $2 }
      END { if (prev != "") print prev "\t" list }
    '
  fi
}

menu_usage() {
  cat >&2 <<'MENU'
usage: ichy-models.sh menu build   [--save <file>]
       ichy-models.sh menu resolve --answer "<answer>" --from <file>
       ichy-models.sh menu values <language|max_effort> [--save <file>]
       ichy-models.sh menu resolve-value --answer "<answer>" --from <file>
       ichy-models.sh menu models [--save <file>]
       ichy-models.sh menu entries --name <model name> [--save <file>]
       ichy-models.sh menu resolve-list --answer "<answer>" --from <file>
MENU
}

menu_trim_answer() { # <answer>
  local t wide
  t="$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  wide=$'\xe3\x80\x80'
  printf '%s' "${t//$wide/ }" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

menu_reprompt() {
  printf 'reprompt\n'
  exit 1
}

menu_parse_single_number() { # <trimmed answer> <max>
  local numbers="$1" max="$2" n sep wide
  wide=$'\xe3\x80\x80'
  numbers="$(printf '%s' "${numbers//$wide/ }" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  sep='([[:space:]]*(,|，|、|・|と|-|~|〜|～)[[:space:]]*|[[:space:]]+)'
  if [[ "$numbers" =~ ^[0-9]+\.?(${sep}[0-9]+\.?)+$ ]]; then
    printf 'multiple\n'
    exit 1
  fi
  if [[ ! "$numbers" =~ ^[0-9]+\.?$ ]]; then
    menu_reprompt
  fi
  n="${numbers%.}"
  n=$((10#$n))
  if ((n < 1 || n > max)); then
    menu_reprompt
  fi
  printf '%s\n' "$n"
}

menu_list_pool_item() {
  field_of_host "$HOST"
}

cmd_menu_build() {
  local save="" out field item
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  field="$(menu_list_pool_item)"
  {
    printf 'host=%s\n' "$HOST"
    printf '1\t%s\tモデル一覧（このハーネス）\n' "$field"
    printf '2\tlanguage\tプロンプトの言語\n'
    printf '3\tmax_effort\tエフォート上限\n'
    printf '4\tadr\tADR の翻訳設定\n'
    printf '5\tmachine_name\tホスト名（claim とロックの判定に使う）\n'
  } | {
    if [[ -n "$save" ]]; then
      tee "$save" || {
        printf 'ichy-models: cannot write %s\n' "$save" >&2
        exit 3
      }
    else
      cat
    fi
  }
}

cmd_menu_resolve() {
  local answer="" from="" trimmed="" n line host_line=0
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^host= ]]; then
      host_line=1
      continue
    fi
    [[ -n "$line" ]] || continue
    rows+=("$line")
  done <"$from"
  [[ ${#rows[@]} -gt 0 ]] || menu_reprompt
  trimmed="$(menu_trim_answer "$answer")"
  # On failure $n holds the multiple or reprompt word.
  n="$(menu_parse_single_number "$trimmed" "${#rows[@]}")" || {
    printf '%s\n' "$n"
    exit 1
  }
  IFS=$'\t' read -r _num item label <<<"${rows[n - 1]}"
  printf 'item=%s\tlabel=%s\n' "$item" "$label"
}

menu_values_validate_stored() { # <language|max_effort>
  local kind="$1" stored
  [[ "$CONFIG_STATE" == ok && "$CONFIG_FORMAT" == v2 ]] || return 0
  case "$kind" in
    language)
      stored_language >/dev/null || return 0
      while IFS= read -r stored; do
        if ! is_language "$stored"; then
          printf 'ichy-models: invalid language: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
          exit 2
        fi
      done < <(stored_language_values)
      ;;
    max_effort)
      stored_max_effort >/dev/null || return 0
      while IFS= read -r stored; do
        if ! is_max_effort "$stored"; then
          printf 'ichy-models: invalid max_effort: %s in %s\n' "$stored" "$CONFIG_FILE" >&2
          exit 2
        fi
      done < <(stored_max_effort_values)
      ;;
  esac
}

cmd_menu_values() {
  local kind="" save="" effective p n=0 level
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      language | max_effort)
        [[ -z "$kind" ]] || die "duplicate kind: $1"
        kind="$1"
        shift
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$kind" ]] || {
    menu_usage
    exit 2
  }
  config_readable_or_die
  menu_values_validate_stored "$kind"
  case "$kind" in
    language)
      effective="$(effective_language)"
      {
        printf 'kind=language\n'
        if [[ "$effective" == ja ]]; then p='*'; else p=' '; fi
        printf '%s1\tja\t日本語（ja）\n' "$p"
        if [[ "$effective" == en ]]; then p='*'; else p=' '; fi
        printf '%s2\ten\t英語（en）\n' "$p"
        printf ' 3\treset\t既定に戻す（キーを削除。未設定は ja）\n'
      } | {
        if [[ -n "$save" ]]; then
          tee "$save" || {
            printf 'ichy-models: cannot write %s\n' "$save" >&2
            exit 3
          }
        else
          cat
        fi
      }
      ;;
    max_effort)
      effective="$(effective_max_effort)"
      {
        printf 'kind=max_effort\n'
        n=0
        for level in $THINKING_LEVELS; do
          n=$((n + 1))
          if [[ "$effective" == "$level" ]]; then p='*'; else p=' '; fi
          printf '%s%d\t%s\t%s\n' "$p" "$n" "$level" "$level"
        done
        n=$((n + 1))
        printf ' %d\treset\t既定に戻す（キーを削除。未設定は high）\n' "$n"
      } | {
        if [[ -n "$save" ]]; then
          tee "$save" || {
            printf 'ichy-models: cannot write %s\n' "$save" >&2
            exit 3
          }
        else
          cat
        fi
      }
      ;;
  esac
}

cmd_menu_resolve_value() {
  local answer="" from="" trimmed="" n line kind="" 
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^kind= ]]; then
      kind="${line#kind=}"
      continue
    fi
    [[ -n "$line" ]] || continue
    rows+=("$line")
  done <"$from"
  [[ -n "$kind" && ${#rows[@]} -gt 0 ]] || menu_reprompt
  trimmed="$(menu_trim_answer "$answer")"
  # On failure $n holds the multiple or reprompt word.
  n="$(menu_parse_single_number "$trimmed" "${#rows[@]}")" || {
    printf '%s\n' "$n"
    exit 1
  }
  line="${rows[n - 1]}"
  line="$(printf '%s' "$line" | sed 's/^[* ]//')"
  IFS=$'\t' read -r _num code label <<<"$line"
  if [[ "$code" == reset ]]; then
    printf 'reset=yes\n'
  else
    printf 'value=%s\n' "$code"
  fi
}

# The stored list of the host, one entry per line, checked like get. Prints
# nothing when the list is unset.
menu_stored_entries() {
  local field value
  field="$(field_of_host "$HOST")"
  v2_list_valid_or_die "$field"
  value="$(read_value "$field")" || return 0
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value" | tr ',' '\n'
}

# Save first, then print: a failed save shows no list to answer.
menu_emit_list() { # <text> <save file or empty>
  if [[ -n "$2" ]]; then
    { printf '%s\n' "$1" >"$2"; } 2>/dev/null || die "cannot write $2"
  fi
  printf '%s\n' "$1"
}

cmd_menu_models() {
  local save="" stored rows out
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 && -n "$2" ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  config_readable_or_die
  stored="$(menu_stored_entries)" || exit $?
  rows="$(cmd_candidates)" || exit $?
  if [[ -z "$rows" ]]; then
    printf 'ichy-models: no model candidates\n' >&2
    exit 3
  fi
  # The first input is the stored list, the second the candidates.
  out="$(LC_ALL=C awk -v host="$HOST" "$AWK_MODEL_NAME"'
    FNR == NR {
      if ($0 == "") next
      entries++
      if (host == "pi") sub(/^[^\/]*\//, "")
      else sub(/^cursor-/, "")
      current[model_name($0)] = 1
      next
    }
    FNR == 1 { print "kind=models" }
    {
      split($0, cols, "\t")
      mark = (cols[1] in current) ? "*" : " "
      print mark FNR "\t" $0
      last = FNR
    }
    END {
      mark = entries ? " " : "*"
      last++
      print mark last "\t-\t一覧なし"
    }
  ' <(printf '%s\n' "$stored") <(printf '%s\n' "$rows"))"
  menu_emit_list "$out" "$save"
}

cmd_menu_entries() {
  local save="" name="" stored rows out
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --save)
        [[ $# -ge 2 && -n "$2" ]] || die "--save needs a value"
        save="$2"
        shift 2
        ;;
      --name)
        [[ $# -ge 2 ]] || die "--name needs a value"
        name="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$name" ]] || {
    menu_usage
    exit 2
  }
  config_readable_or_die
  stored="$(menu_stored_entries)" || exit $?
  rows="$(cmd_candidates --name "$name" --annotate)" || exit $?
  if [[ -z "$rows" ]]; then
    printf 'ichy-models: no candidates for the model name: %s\n' "$name" >&2
    exit 3
  fi
  out="$(LC_ALL=C awk -F '\t' -v host="$HOST" '
    FNR == NR { current[$0] = 1; next }
    FNR == 1 { print "kind=entries" }
    {
      entry = (host == "pi") ? $1 "/" $2 : $1
      mark = (entry in current) ? "*" : " "
      print mark FNR "\t" entry "\t[" $NF "]"
    }
  ' <(printf '%s\n' "$stored") <(printf '%s\n' "$rows"))"
  menu_emit_list "$out" "$save"
}

cmd_menu_resolve_list() {
  local answer="" from="" kind="" line rest sep piece n code _num _label out="" none=0 picked=0
  local -a rows=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --answer)
        [[ $# -ge 2 ]] || die "--answer needs a value"
        answer="$2"
        shift 2
        ;;
      --from)
        [[ $# -ge 2 ]] || die "--from needs a value"
        from="$2"
        shift 2
        ;;
      *)
        die "unknown argument: $1"
        ;;
    esac
  done
  [[ -n "$answer" && -n "$from" ]] || {
    menu_usage
    exit 2
  }
  [[ -f "$from" && -r "$from" ]] || die "no saved menu: $from"
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$kind" ]]; then
      kind="$line"
      continue
    fi
    [[ -z "$line" ]] || rows+=("$line")
  done <"$from"
  [[ "$kind" == kind=models || "$kind" == kind=entries ]] && [[ ${#rows[@]} -gt 0 ]] ||
    die "not a saved model list menu: $from"
  kind="${kind#kind=}"

  rest="$(menu_trim_answer "$answer")"
  sep='([[:space:]]*(,|，|、|・|と)[[:space:]]*|[[:space:]]+)'
  [[ "$rest" =~ ^[0-9]+\.?(${sep}[0-9]+\.?)*$ ]] || menu_reprompt
  # Only digits, dots and separators are left, so every digit run is a number.
  while [[ "$rest" =~ ([0-9]+) ]]; do
    piece="${BASH_REMATCH[1]}"
    rest="${rest#*"$piece"}"
    while [[ "$piece" == 0?* ]]; do piece="${piece#0}"; done
    # A longer number is out of range, and could overflow the comparison.
    [[ ${#piece} -le 9 ]] || menu_reprompt
    n="$piece"
    ((n >= 1 && n <= ${#rows[@]})) || menu_reprompt
    IFS=$'\t' read -r _num code _label <<<"${rows[n - 1]# }"
    picked=$((picked + 1))
    if [[ "$kind" == models && "$code" == - ]]; then
      none=1
    elif [[ "$kind" == models ]]; then
      out="${out}name=$code$NL"
    elif [[ "$NL$out" != *"${NL}entry=$code$NL"* ]]; then
      out="${out}entry=$code$NL"
    fi
  done
  if [[ "$none" -eq 1 ]]; then
    # No list and a model contradict each other: never clear the list on that.
    [[ "$picked" -eq 1 ]] || menu_reprompt
    out="none=yes$NL"
  fi
  printf '%s' "$out"
}

cmd_menu() {
  local sub="${1:-}"
  shift || true
  case "$sub" in
    build) cmd_menu_build "$@" ;;
    resolve) cmd_menu_resolve "$@" ;;
    values) cmd_menu_values "$@" ;;
    resolve-value) cmd_menu_resolve_value "$@" ;;
    models) cmd_menu_models "$@" ;;
    entries) cmd_menu_entries "$@" ;;
    resolve-list) cmd_menu_resolve_list "$@" ;;
    "")
      menu_usage
      exit 2
      ;;
    *)
      die "unknown menu subcommand: $sub"
      ;;
  esac
}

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
