#!/usr/bin/env bash
# Manage the list of models ichy-mode may use, one list per host.
#
#   ichy-models.sh show [--host pi|cursor|claude]
#   ichy-models.sh path [--host pi|cursor|claude]
#   ichy-models.sh host
#   ichy-models.sh list [--host pi|cursor|claude]
#   ichy-models.sh get <pool|cursor_pool|claude_pool> [--host H]
#   ichy-models.sh set [--pool LIST] [--cursor-pool LIST] [--claude-pool LIST] [--check] [--host H]
#   ichy-models.sh unset [--host H]
#   ichy-models.sh range <implementer|reviewer|techlead|staff> [--host H]
#   ichy-models.sh validate [--host H]
#   ichy-models.sh candidates [--name N] [--provider P] [--annotate] [--host H]
#   ichy-models.sh pdm-baseline <capture [--slug S] [--effort LEVEL]|show>
#
# One file, three sections, one key each: [pi] pool (provider/model entries),
# [cursor] cursor_pool and [claude] claude_pool (model slugs). Entries are
# comma-separated, in the order the user picked them, concrete values only
# (inherit is not an entry). An empty or missing list means every child
# inherits the PdM (parent) model. Roles have no settings: a child's role only
# picks its strength range, and the PdM picks one entry per launch.
#
# list prints the list of the selected host on one line (exit 1 when unset).
# get prints one list. get pool and list on pi drop the entries
# `pi --list-models` does not list (order kept); without pi or with a failing
# list they print the stored list as is. A list with no entry left is unset.
# The model of a pi entry is everything after the first /, so an @ is part of
# the model id. set writes lists; an empty value deletes the key. --check
# looks up every --pool entry in `pi --list-models` (exit 3 without pi).
# unset deletes the list of the selected host.
#
# Config: ${ICHY_SETUP_CONFIG} if set, else
#         ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
#         A headerless key lands in the section that owns it.
#         Format v1 has one `version=1` line before the first section. A file
#         without that line is the old format, v0. v0 has no content
#         compatibility with v1: v1 never reads v0 as a list and never migrates
#         or converts it. The old split files (models-pi.conf /
#         models-cursor.conf) and old keys (role keys, pdm_*) are ignored
#         entirely: not read, rewritten, deleted, inspected or reported.
#         - v0 read commands (show, list, get, set, unset) warn once on stderr
#           and treat the list as unset. validate reports v0 (exit 2).
#         - set replaces a v0 file with a fresh v1 file holding only the given
#           lists. unset leaves a v0 file unchanged.
#         - Any other version is unsupported: reads warn and see no list,
#           set/unset refuse (exit 2), validate fails (exit 2).
#         - A read error, including an I/O error in the middle of the file, is
#           never EOF: read commands and validate exit 2 with the path, and
#           set/unset exit 2 without writing. validate exits 0 only for a
#           missing config or a valid one.
#         - A config path that exists but is not a regular file is refused.
#         - write commands replace the file through a temporary file and one
#           mv. Comments, version=1 and unrelated lines stay in place. No lock.
#         - No read command ever replaces or deletes a file.
#
# Host detection: ICHY_SETUP_HOST, then PI_* env (pi), then CLAUDECODE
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
# Exit: 0 ok / 1 unset (get, list) / 2 usage or validation error, unsupported
#       format or unreadable config (validate), or a write that failed
#       (nothing is written) /
#       3 prerequisite missing (pi for --check; the list CLI for candidates)
set -euo pipefail

ROLES="implementer reviewer techlead staff"
LIST_FIELDS="pool cursor_pool claude_pool"
HOSTS="pi cursor claude"
THINKING_LEVELS="off none minimal low medium high xhigh max"
# A value that means "inherit the parent session". Never a list entry.
INHERIT="inherit"
FORMAT_VERSION=1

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
CONFIG_STATE="" # "", missing, ok, error, notfile
CONFIG_VERSION=""
WARN_ON_LOAD=1
REBUILD_HINT="rebuild the list with ichy-setup"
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

# The format version: 0 when no version= line sits before the first section,
# the value when there is one, invalid when it repeats.
version_of_contents() { # <contents>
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
  if [[ $count -eq 0 ]]; then
    printf '0\n'
  elif [[ $count -eq 1 ]]; then
    printf '%s\n' "$v"
  else
    printf 'invalid\n'
  fi
}

warn_unsupported_version() {
  if [[ "$CONFIG_VERSION" == "0" ]]; then
    printf 'ichy-models: %s has old format v0; it is not read (%s)\n' "$CONFIG_FILE" "$REBUILD_HINT" >&2
  else
    printf 'ichy-models: %s has unsupported format version %s; it is not read (%s)\n' \
      "$CONFIG_FILE" "$CONFIG_VERSION" "$REBUILD_HINT" >&2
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
  elif ! CONFIG_CONTENT="$(cat -- "$file" 2>/dev/null)"; then
    CONFIG_STATE="error"
  else
    CONFIG_STATE="ok"
    CONFIG_VERSION="$(version_of_contents "$CONFIG_CONTENT")"
  fi
  if [[ "$WARN_ON_LOAD" -eq 1 && "$CONFIG_STATE" == "ok" && "$CONFIG_VERSION" != "1" ]]; then
    warn_unsupported_version
  fi
}

config_readable_or_die() {
  load_config
  case "$CONFIG_STATE" in
    missing | ok) ;;
    notfile) die "$CONFIG_FILE is not a regular file" ;;
    *) die "cannot read $CONFIG_FILE" ;;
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

field_of_host() { # <host>
  case "$1" in
    cursor) printf 'cursor_pool\n' ;;
    claude) printf 'claude_pool\n' ;;
    *) printf 'pool\n' ;;
  esac
}

# A headerless key lands in the section that owns its field. After a header,
# the key stays in that section.
place_of_key() { # <key> <current-section-or-empty>
  local key="$1" current="$2"
  if [[ -n "$current" ]]; then
    printf '%s\n' "$current"
    return 0
  fi
  case "$key" in
    cursor_pool | *_cursor_model | *_cursor_pool) printf 'cursor\n' ;;
    claude_pool | *_claude_model | *_claude_pool) printf 'claude\n' ;;
    *) printf 'pi\n' ;;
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
# stored pool is printed as is. Fails when no entry is left.
usable_pool() { # <pool>
  local out
  if ! read_model_list; then
    printf '%s\n' "$1"
    return 0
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
  printf '%s\n' "$out"
}

read_value_from_content() { # <field>; fails when unset/empty
  local field="$1" section current place line k found=""
  section="$(section_of_field "$field")"
  current=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\[(pi|cursor|claude)\][[:space:]]*$ ]]; then
      current="${BASH_REMATCH[1]}"
      continue
    fi
    [[ "$line" =~ ^([A-Za-z0-9_]+)=(.*)$ ]] || continue
    k="${BASH_REMATCH[1]}"
    [[ "$k" == "$field" ]] || continue
    place="$(place_of_key "$k" "$current")"
    [[ "$place" == "$section" ]] || continue
    found="${BASH_REMATCH[2]}"
  done <<<"$CONFIG_CONTENT"
  [[ -n "$found" ]] || return 1
  printf '%s\n' "$found"
}

read_value() { # <field>; fails when unset/empty or the format is not v1
  config_readable_or_die
  [[ "$CONFIG_STATE" == "ok" && "$CONFIG_VERSION" == "1" ]] || return 1
  read_value_from_content "$1"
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

# Rewrite src into dst. Drop drop_key only from add_section, and append
# add_value there when it is non-empty. Every other line (comments, version=1,
# unknown keys, repeated keys) stays in its section or preamble in order.
# Every read and write error is returned so a partial read never becomes an
# empty destination.
rewrite_file() { # <src> <dst> <drop_key> <add_section> <add_value>
  local src="$1" dst="$2" drop_key="$3" add_section="$4" add_value="$5"
  local content line k place current
  local -a pre_lines=() pi_lines=() cursor_lines=() claude_lines=()
  current=""
  [[ -f "$src" && -r "$src" ]] || return 1
  if ! content="$(cat -- "$src" 2>/dev/null)"; then return 1; fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\[(pi|cursor|claude)\][[:space:]]*$ ]]; then
      current="${BASH_REMATCH[1]}"
      continue
    fi
    if [[ -z "$current" && "$line" == version=* ]]; then
      pre_lines+=("$line")
      continue
    fi
    if [[ "$line" =~ ^([A-Za-z0-9_]+)= ]]; then
      k="${BASH_REMATCH[1]}"
      place="$(place_of_key "$k" "$current")" || return 1
      if [[ "$place" == "cursor" ]]; then
        cursor_lines+=("$line")
      elif [[ "$place" == "claude" ]]; then
        claude_lines+=("$line")
      else
        pi_lines+=("$line")
      fi
      continue
    fi
    [[ -n "$line" ]] || continue
    if [[ -z "$current" ]]; then
      pre_lines+=("$line")
    elif [[ "$current" == "cursor" ]]; then
      cursor_lines+=("$line")
    elif [[ "$current" == "claude" ]]; then
      claude_lines+=("$line")
    else
      pi_lines+=("$line")
    fi
  done <<<"$content"

  : >"$dst" || return 1
  if [[ ${#pre_lines[@]} -gt 0 ]]; then
    emit_preamble "$dst" "${pre_lines[@]}" || return 1
  fi
  if [[ ${#pi_lines[@]} -gt 0 ]]; then
    emit_section "$dst" pi "$drop_key" "$add_section" "$add_value" "${pi_lines[@]}" || return 1
  else
    emit_section "$dst" pi "$drop_key" "$add_section" "$add_value" || return 1
  fi
  if [[ ${#cursor_lines[@]} -gt 0 ]]; then
    emit_section "$dst" cursor "$drop_key" "$add_section" "$add_value" "${cursor_lines[@]}" || return 1
  else
    emit_section "$dst" cursor "$drop_key" "$add_section" "$add_value" || return 1
  fi
  if [[ ${#claude_lines[@]} -gt 0 ]]; then
    emit_section "$dst" claude "$drop_key" "$add_section" "$add_value" "${claude_lines[@]}" || return 1
  else
    emit_section "$dst" claude "$drop_key" "$add_section" "$add_value" || return 1
  fi
}

# Lines are positional arguments. bash 3.2 has no namerefs.
emit_preamble() { # <dst> [line...]
  local dst="$1" line
  shift
  for line in "$@"; do
    printf '%s\n' "$line" >>"$dst" || return 1
  done
}

emit_section() { # <dst> <name> <drop_key> <add_section> <add_value> [line...]
  local dst="$1" name="$2" drop_key="$3" add_section="$4" add_value="$5"
  local line k
  shift 5
  printf '[%s]\n' "$name" >>"$dst" || return 1
  while [[ $# -gt 0 ]]; do
    line="$1"
    shift
    if [[ "$line" =~ ^([A-Za-z0-9_]+)= ]]; then
      k="${BASH_REMATCH[1]}"
      if [[ "$k" == "$drop_key" && "$name" == "$add_section" ]]; then continue; fi
    fi
    printf '%s\n' "$line" >>"$dst" || return 1
  done
  if [[ -n "$drop_key" && "$name" == "$add_section" && -n "$add_value" ]]; then
    printf '%s=%s\n' "$drop_key" "$add_value" >>"$dst" || return 1
  fi
}

# Write every given list in one replacement: the lists are applied one by one
# to temporary files, and only the last one replaces the config (one mv).
# A missing config or a v0 file starts from a fresh v1 skeleton; a v0 file's
# old content is intentionally discarded. A failure leaves the config as it
# was and removes the temporary files.
write_lists() { # <field> <value> [<field> <value>...]; an empty value removes the key
  local file dir src tmp field value
  local -a tmps=()
  file="$(config_file_path)"
  load_config
  check_config_target "$file" "nothing was written"
  case "$CONFIG_STATE" in
    missing | ok) ;;
    notfile) die "$file is not a regular file; nothing was written" ;;
    *) die "cannot read $file; nothing was written" ;;
  esac
  if [[ "$CONFIG_STATE" == "ok" && "$CONFIG_VERSION" != "1" && "$CONFIG_VERSION" != "0" ]]; then
    die "unsupported format version $CONFIG_VERSION in $file; nothing was written"
  fi
  dir="$(dirname "$file")"
  mkdir -p -- "$dir" || die "cannot create $dir; nothing was written"
  if ! tmp="$(mktemp "$dir/.models.conf.XXXXXX")"; then
    die "cannot create a temporary file next to $file; nothing was written"
  fi
  tmps+=("$tmp")
  if [[ "$CONFIG_STATE" == "ok" && "$CONFIG_VERSION" == "1" ]]; then
    if ! printf '%s\n' "$CONFIG_CONTENT" >"$tmp"; then
      rm -f -- ${tmps[@]+"${tmps[@]}"}
      die "cannot write a temporary file next to $file; nothing was written"
    fi
  else
    if ! {
      printf '%s\n' '# ichy-setup: model list per host (managed by ichy-models.sh).'
      printf 'version=%s\n' "$FORMAT_VERSION"
    } >"$tmp"; then
      rm -f -- ${tmps[@]+"${tmps[@]}"}
      die "cannot write a temporary file next to $file; nothing was written"
    fi
  fi
  src="$tmp"
  while [[ $# -ge 2 ]]; do
    field="$1"
    value="$2"
    shift 2
    if ! tmp="$(mktemp "$dir/.models.conf.XXXXXX")"; then
      rm -f -- ${tmps[@]+"${tmps[@]}"}
      die "cannot create a temporary file next to $file; nothing was written"
    fi
    tmps+=("$tmp")
    if ! rewrite_file "$src" "$tmp" "$field" "$(section_of_field "$field")" "$value"; then
      rm -f -- ${tmps[@]+"${tmps[@]}"}
      die "cannot read $file or write next to it; nothing was written"
    fi
    src="$tmp"
  done
  if ! mv -- "$src" "$file"; then
    rm -f -- ${tmps[@]+"${tmps[@]}"}
    die "cannot replace $file; nothing was written"
  fi
  rm -f -- ${tmps[@]+"${tmps[@]}"}
  # Drop the cached read so callers see the new content.
  CONFIG_STATE=""
  CONFIG_CONTENT=""
  CONFIG_VERSION=""
  cloud_models_conf_push
}

show_list() { # <host> <label>
  local host="$1" label="$2" field value
  field="$(field_of_host "$host")"
  value="$(read_value "$field" || true)"
  printf '\n[%s] %s（%s）\n' "$host" "$field" "$label"
  if [[ -z "$value" ]]; then
    printf '  -（未設定。サブエージェントは PdM のモデルを継承する）\n'
    return 0
  fi
  printf '%s\n' "$value" | tr ',' '\n' | awk '{ printf "  %d. %s\n", NR, $0 }'
}

cmd_show() {
  local file h
  config_readable_or_die
  file="$CONFIG_FILE"
  printf 'host: %s (detected; override with --host or ICHY_SETUP_HOST)\n' "$HOST"
  printf 'config: %s\n' "$file"
  case "$CONFIG_STATE" in
    missing) printf 'status: missing (every child inherits the PdM model)\n' ;;
    ok)
      if [[ "$CONFIG_VERSION" == "1" ]]; then
        printf 'status: found\n'
      elif [[ "$CONFIG_VERSION" == "0" ]]; then
        printf 'status: unsupported format v0 (%s)\n' "$REBUILD_HINT"
      else
        printf 'status: unsupported format version %s (%s)\n' "$CONFIG_VERSION" "$REBUILD_HINT"
      fi
      ;;
  esac
  show_list "$HOST" 'このホストで使う一覧'
  for h in $HOSTS; do
    [[ "$h" != "$HOST" ]] || continue
    show_list "$h" 'このホストでは使わない'
  done
  show_strength_section
}

cmd_list() {
  local field value
  [[ $# -eq 0 ]] || die "unknown option: $1"
  field="$(field_of_host "$HOST")"
  if [[ "$field" == "pool" ]] && read_value pool >/dev/null; then read_model_list || true; fi
  value="$(resolve_list "$field")" || exit 1
  [[ -n "$value" ]] || exit 1
  # The trimmed entries: callers split on commas and match whole entries.
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value"
}

cmd_get() {
  local field value
  [[ $# -ge 1 ]] || die "get needs a field ($LIST_FIELDS)"
  field="$1"
  shift
  [[ $# -eq 0 ]] || die "unknown option: $1"
  if is_role "$field"; then
    die "roles have no settings (the model list is one per host; use: get $LIST_FIELDS)"
  fi
  is_list_field "$field" || die "unknown field: $field (expected: $LIST_FIELDS)"
  if [[ "$field" == "pool" ]] && read_value pool >/dev/null; then read_model_list || true; fi
  value="$(resolve_list "$field")" || exit 1
  value="$(normalize_list "$field" "$value")" || die "invalid $field: $value"
  printf '%s\n' "$value"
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
  done
}

cmd_set() {
  local pl_set=0 pl_val="" cp_set=0 cp_val="" clp_set=0 clp_val="" check=0
  local pl="" cp="" clp=""
  if [[ $# -ge 1 && "$1" != -* ]]; then
    if is_role "$1"; then
      die "roles have no settings (set the one list per host: --pool / --cursor-pool / --claude-pool)"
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
      --check)
        check=1; shift ;;
      --provider | --provider=* | --model | --model=* | --thinking | --thinking=* | \
        --effort | --effort=* | --cursor-model | --cursor-model=* | --claude-model | \
        --claude-model=* | --fallback | --fallback=* | --strength-min | --strength-min=* | \
        --strength-max | --strength-max=* | --inherit)
        die "${1%%=*} is retired: the model list is one per host (use --pool / --cursor-pool / --claude-pool)"
        ;;
      -h | --help)
        usage; exit 0 ;;
      *)
        die "unknown option: $1" ;;
    esac
  done
  [[ $pl_set -eq 1 || $cp_set -eq 1 || $clp_set -eq 1 ]] ||
    die "nothing to set (use --pool / --cursor-pool / --claude-pool)"
  if [[ $pl_set -eq 1 && -n "$pl_val" ]]; then
    pl="$(normalize_pool "$pl_val")" || die "invalid pool: $pl_val"
    pl="$(dedupe_list "$pl")"
  fi
  if [[ $cp_set -eq 1 && -n "$cp_val" ]]; then
    cp="$(normalize_slug_list "$cp_val")" || die "invalid cursor pool: $cp_val"
    cp="$(dedupe_list "$cp")"
  fi
  if [[ $clp_set -eq 1 && -n "$clp_val" ]]; then
    clp="$(normalize_slug_list "$clp_val")" || die "invalid claude pool: $clp_val"
    clp="$(dedupe_list "$clp")"
  fi
  if [[ $check -eq 1 ]]; then
    [[ -n "$pl" ]] || die "--check needs a non-empty --pool (slug lists cannot be checked)"
    check_pool_entries "$pl"
  fi
  local -a writes=()
  if [[ $pl_set -eq 1 ]]; then writes+=(pool "$pl"); fi
  if [[ $cp_set -eq 1 ]]; then writes+=(cursor_pool "$cp"); fi
  if [[ $clp_set -eq 1 ]]; then writes+=(claude_pool "$clp"); fi
  write_lists "${writes[@]}"
  printf 'updated: pool=%s cursor_pool=%s claude_pool=%s\n' \
    "$(read_value pool || printf -- -)" "$(read_value cursor_pool || printf -- -)" \
    "$(read_value claude_pool || printf -- -)"
}

cmd_unset() {
  local file field
  if [[ $# -ge 1 ]]; then
    if is_role "$1"; then
      die "roles have no settings (unset clears the list of the selected host)"
    fi
    die "unexpected argument: $1"
  fi
  load_config
  file="$CONFIG_FILE"
  case "$CONFIG_STATE" in
    missing)
      printf 'no settings: %s\n' "$file"
      return 0
      ;;
    notfile) die "$file is not a regular file; nothing was written" ;;
    error) die "cannot read $file; nothing was written" ;;
  esac
  if [[ "$CONFIG_VERSION" == "0" ]]; then
    printf 'no settings: %s\n' "$file"
    return 0
  fi
  if [[ "$CONFIG_VERSION" != "1" ]]; then
    die "unsupported format version $CONFIG_VERSION in $file; nothing was written"
  fi
  field="$(field_of_host "$HOST")"
  write_lists "$field" ""
  printf 'cleared %s: %s\n' "$field" "$file"
}

validate_file() { # <file>
  local file field value errors=0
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
  esac
  if [[ "$CONFIG_VERSION" == "0" ]]; then
    printf 'unsupported format v0 (not read; %s): %s\n' "$REBUILD_HINT" "$file" >&2
    return 2
  fi
  if [[ "$CONFIG_VERSION" != "1" ]]; then
    printf 'unsupported format version %s (not read; %s): %s\n' \
      "$CONFIG_VERSION" "$REBUILD_HINT" "$file" >&2
    return 2
  fi
  for field in $LIST_FIELDS; do
    value="$(read_value_from_content "$field" || true)"
    if [[ -n "$value" ]] && ! normalize_list "$field" "$value" >/dev/null; then
      printf 'invalid %s: %s\n' "$field" "$value" >&2
      errors=$((errors + 1))
    fi
  done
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
is_host "$HOST" || die "unknown host: $HOST (expected: $HOSTS)"

cmd="${1:-}"
if [[ $# -gt 0 ]]; then shift; fi
# Commands that read the config load it here, in the main shell, so it is read
# once and the format warning is printed once. validate reports the format
# itself.
case "$cmd" in
  validate) WARN_ON_LOAD=0 ;;
esac
case "$cmd" in
  show | list | get | set | unset)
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
  migrate) die "migrate is retired: old format files are not converted ($REBUILD_HINT)" ;;
  candidates) cmd_candidates "$@" ;;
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
