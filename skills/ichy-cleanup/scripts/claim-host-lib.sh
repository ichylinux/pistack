# The host name of claims, locks, and run records. Sourced, not executed. Bash 3.2.
# Needs no other library. Only claim.sh sources this file: sourcing it again
# clears the host name already decided.
#
# The host name written to claims, locks, and run records is machine-name in the
# [pistack] section of models.conf when it is set, else the OS name (hostname).
# It is decided once per process and kept in the variables below, so call
# claim_resolve_host, claim_refresh_host, and claim_host_relation outside $(...).
# They start empty here: values from the environment are not trusted.
CLAIM_HOST_STATE=""  # "", ok, or bad (the config is unreadable or invalid)
CLAIM_HOST_NAME=""   # the name in use
CLAIM_CONF_NAME=""   # the configured name, empty when unset
CLAIM_OLD_HOSTS=""   # earlier configured names, newline-separated
CLAIM_OS_HOST=""
CLAIM_OS_HOST_DONE=0
CLAIM_HOST_WARNED=0
CLAIM_CONFIG_PATH=""
CLAIM_RELATION=""

# Sets CLAIM_OS_HOST.
claim_os_host() {
  [[ "$CLAIM_OS_HOST_DONE" -eq 0 ]] || return 0
  local h=""
  if command -v hostname >/dev/null 2>&1; then
    h="$(hostname 2>/dev/null || true)"
  fi
  if [[ -z "$h" ]]; then
    h="$(uname -n 2>/dev/null || true)"
  fi
  h="${h%%$'\r'*}"
  CLAIM_OS_HOST="${h%%$'\n'*}"
  CLAIM_OS_HOST_DONE=1
}

# Sets CLAIM_CONFIG_PATH by the same rule as ichy-models.sh. Fails when no
# environment variable gives a path.
claim_config_path() {
  CLAIM_CONFIG_PATH=""
  if [[ -n "${ICHY_SETUP_CONFIG:-}" ]]; then
    CLAIM_CONFIG_PATH="$ICHY_SETUP_CONFIG"
  elif [[ -n "${ICHY_SETUP_CONFIG_DIR:-}" ]]; then
    CLAIM_CONFIG_PATH="$ICHY_SETUP_CONFIG_DIR/models.conf"
  elif [[ -n "${XDG_CONFIG_HOME:-}" ]]; then
    CLAIM_CONFIG_PATH="$XDG_CONFIG_HOME/pistack/models.conf"
  elif [[ -n "${HOME+x}" ]]; then
    CLAIM_CONFIG_PATH="$HOME/.config/pistack/models.conf"
  else
    return 1
  fi
}

# 1 to 63 ASCII characters. The characters are listed one by one because a
# range such as A-Z depends on the locale.
claim_machine_name_ok() { # <name>
  case "$1" in
    "" | [._-]*) return 1 ;;
    *[!ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._-]*) return 1 ;;
  esac
  [[ ${#1} -le 63 ]]
}

claim_list_has() { # <newline-separated list> <item>
  case $'\n'"$1"$'\n' in
    *$'\n'"$2"$'\n'*) return 0 ;;
  esac
  return 1
}

# Reads machine-name and old-machine-name from the text of models.conf without
# git, so a broken line elsewhere does not change the host name. Sets:
#   CLAIM_PARSED_NAME   the configured name, empty when unset or invalid
#   CLAIM_PARSED_VALID  every valid machine-name value, newline-separated
#   CLAIM_PARSED_OLD    the valid old names, newline-separated, no repeats
#   CLAIM_PARSED_BAD_NAME, CLAIM_PARSED_BAD_OLD  the invalid values, for display;
#     they can be empty, so *_SET (0 or 1) says whether there is one
#   CLAIM_PARSED_ERROR  why the text is invalid, empty when it is valid
# Returns 1 when a value is invalid, missing, or machine-name is repeated.
claim_parse_machine_name() { # <contents>
  local text="$1" line key value active=0 count=0 names=""
  local nl=$'\n' blank=$' \t'
  CLAIM_PARSED_NAME=""
  CLAIM_PARSED_VALID=""
  CLAIM_PARSED_OLD=""
  CLAIM_PARSED_BAD_NAME=""
  CLAIM_PARSED_BAD_OLD=""
  CLAIM_PARSED_BAD_NAME_SET=0
  CLAIM_PARSED_BAD_OLD_SET=0
  CLAIM_PARSED_ERROR=""
  text="${text#$'\357\273\277'}"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    line="${line#"${line%%[!$blank]*}"}"
    if [[ "$line" == "["* ]]; then
      active=0
      [[ "$line" == *"]"* ]] || continue
      case "${line%%"]"*}" in
        "["[Pp][Ii][Ss][Tt][Aa][Cc][Kk]) active=1 ;;
      esac
      line="${line#*"]"}"
    fi
    [[ "$active" -eq 1 ]] || continue
    line="${line%%[#;]*}"
    key="${line%%=*}"
    key="${key#"${key%%[!$blank]*}"}"
    key="${key%"${key##*[!$blank]}"}"
    value=""
    if [[ "$line" == *"="* ]]; then
      value="${line#*=}"
      value="${value#"${value%%[!$blank]*}"}"
      value="${value%"${value##*[!$blank]}"}"
    fi
    case "$key" in
      [Mm][Aa][Cc][Hh][Ii][Nn][Ee]-[Nn][Aa][Mm][Ee])
        count=$((count + 1))
        names="${names:+$names, }${value//[[:cntrl:]]/?}"
        if ! claim_machine_name_ok "$value"; then
          CLAIM_PARSED_BAD_NAME_SET=1
        elif ! claim_list_has "$CLAIM_PARSED_VALID" "$value"; then
          CLAIM_PARSED_VALID="${CLAIM_PARSED_VALID:+$CLAIM_PARSED_VALID$nl}$value"
        fi
        ;;
      [Oo][Ll][Dd]-[Mm][Aa][Cc][Hh][Ii][Nn][Ee]-[Nn][Aa][Mm][Ee])
        if ! claim_machine_name_ok "$value"; then
          CLAIM_PARSED_BAD_OLD="${CLAIM_PARSED_BAD_OLD:+$CLAIM_PARSED_BAD_OLD, }${value//[[:cntrl:]]/?}"
          CLAIM_PARSED_BAD_OLD_SET=1
        elif ! claim_list_has "$CLAIM_PARSED_OLD" "$value"; then
          CLAIM_PARSED_OLD="${CLAIM_PARSED_OLD:+$CLAIM_PARSED_OLD$nl}$value"
        fi
        ;;
    esac
  done <<<"$text"
  if [[ "$CLAIM_PARSED_BAD_NAME_SET" -eq 1 || "$count" -gt 1 ]]; then
    CLAIM_PARSED_BAD_NAME_SET=1
    CLAIM_PARSED_BAD_NAME="$names"
    if [[ "$count" -gt 1 ]]; then
      CLAIM_PARSED_ERROR="machine-name is set $count times"
    else
      CLAIM_PARSED_ERROR="invalid machine-name: ${names:-(no value)}"
    fi
    return 1
  fi
  CLAIM_PARSED_NAME="$CLAIM_PARSED_VALID"
  if [[ "$CLAIM_PARSED_BAD_OLD_SET" -eq 1 ]]; then
    CLAIM_PARSED_ERROR="invalid old-machine-name: ${CLAIM_PARSED_BAD_OLD:-(no value)}"
    return 1
  fi
  return 0
}

claim_warn_host_config() { # <reason>
  [[ "$CLAIM_HOST_WARNED" -eq 0 ]] || return 0
  CLAIM_HOST_WARNED=1
  printf 'claim: cannot decide the host name from %s: %s\n' "$CLAIM_CONFIG_PATH" "$1" >&2
}

# Reads the config. Changes the names only when it succeeds.
claim_load_host_config() {
  local contents name="" old=""
  if claim_config_path && [[ -e "$CLAIM_CONFIG_PATH" || -L "$CLAIM_CONFIG_PATH" ]]; then
    if [[ ! -f "$CLAIM_CONFIG_PATH" ]]; then
      claim_warn_host_config "not a regular file"
      return 1
    fi
    # The dot tells a failed read from an empty file.
    if ! contents="$(cat -- "$CLAIM_CONFIG_PATH" 2>/dev/null && printf .)"; then
      claim_warn_host_config "cannot read the file"
      return 1
    fi
    if ! claim_parse_machine_name "${contents%.}"; then
      claim_warn_host_config "$CLAIM_PARSED_ERROR"
      return 1
    fi
    name="$CLAIM_PARSED_NAME"
    old="$CLAIM_PARSED_OLD"
  fi
  CLAIM_CONF_NAME="$name"
  CLAIM_OLD_HOSTS="$old"
  CLAIM_HOST_NAME="${name:-$CLAIM_OS_HOST}"
  CLAIM_HOST_STATE=ok
  return 0
}

# Reads the config again. After a first success, a failed read keeps the names
# and still returns 0, so a run can release what it holds.
claim_refresh_host() {
  claim_os_host
  claim_load_host_config && return 0
  [[ "$CLAIM_HOST_STATE" != ok ]] || return 0
  CLAIM_HOST_NAME="$CLAIM_OS_HOST"
  CLAIM_HOST_STATE=bad
  return 1
}

# Decides the names once. A failure is kept too, and returns 1 every time.
claim_resolve_host() {
  case "$CLAIM_HOST_STATE" in
    ok) return 0 ;;
    bad) return 1 ;;
  esac
  claim_refresh_host
}

# Prints the host name in use: the OS name when the config is unusable.
claim_self_host() {
  claim_resolve_host || true
  printf '%s\n' "$CLAIM_HOST_NAME"
}

# Sets CLAIM_RELATION for the host of a record: self, old (an earlier name of
# this host, or of another host that took the name over), unknown (this host's
# names cannot be read), or other.
claim_host_relation() { # <host>
  claim_resolve_host || true
  if [[ "$1" == "$CLAIM_HOST_NAME" || ( -n "$CLAIM_OS_HOST" && "$1" == "$CLAIM_OS_HOST" ) ]]; then
    CLAIM_RELATION=self
  elif [[ "$CLAIM_HOST_STATE" == bad ]]; then
    CLAIM_RELATION=unknown
  elif [[ -n "$1" ]] && claim_list_has "$CLAIM_OLD_HOSTS" "$1"; then
    CLAIM_RELATION=old
  else
    CLAIM_RELATION=other
  fi
}
