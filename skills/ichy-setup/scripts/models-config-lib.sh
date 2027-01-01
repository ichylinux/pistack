# models.conf: where it is, reading it, its single values, writing it, and the
# cloud sync.
# Sourced by ichy-models.sh, not executed, and not used alone: it uses the
# constants, die, and HOST of ichy-models.sh and functions of the other
# models-*-lib.sh. Bash 3.2.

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
# other commands work from a copy of skills/ichy-setup/scripts alone.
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
