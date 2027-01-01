# Claim files and mkdir locks for one worktree.
# Sourced by pick-resume, cleanup, numbering, fetch-origin, and session-claim.
# A claim lives at <parent of sessions>/claims/<slug>.claim.
# When sessions is <cwd>/.pistack/sessions, that is <cwd>/.pistack/claims/<slug>.claim,
# and locks and claim staging files live under <cwd>/.pistack/tmp/locks/.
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
CLAIM_HARNESS=""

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

# Prints pi, cursor, or claude in the order of detect_host in ichy-models.sh.
# Prints an empty line when nothing tells the harness: it is only shown, so it
# is not guessed.
claim_self_harness() {
  local harness=""
  if [[ -n "${ICHY_SETUP_HOST:-}" ]]; then
    harness="$ICHY_SETUP_HOST"
  elif [[ -n "${PI_CODING_AGENT:-}${PI_SESSION_ID:-}${PI_MODEL:-}" ]]; then
    harness=pi
  elif [[ -n "${CLAUDECODE:-}" ]]; then
    harness=claude
  elif [[ "${TERM_PROGRAM:-}" == [Cc]ursor* ||
    -n "${CURSOR_TRACE_ID:-}${CURSOR_AGENT:-}${CURSOR_SESSION_ID:-}" ]]; then
    harness=cursor
  fi
  claim_known_harness "$harness"
}

claim_known_harness() { # <value>; prints it, or an empty line when unknown
  case "$1" in
    pi | cursor | claude) printf '%s\n' "$1" ;;
    *) printf '\n' ;;
  esac
}

# Prints the holder of the loaded claim for people. Output read by scripts uses
# $CLAIM_HOST:$CLAIM_OWNER instead.
claim_holder() {
  printf '%s%s:%s\n' "$CLAIM_HOST" "${CLAIM_HARNESS:+/$CLAIM_HARNESS}" "$CLAIM_OWNER"
}

claim_self_owner() {
  if [[ -n "${CURSOR_SESSION_ID:-}" ]]; then
    printf '%s\n' "$CURSOR_SESSION_ID"
  elif [[ -n "${PI_SESSION_ID:-}" ]]; then
    printf '%s\n' "$PI_SESSION_ID"
  else
    printf '\n'
  fi
}

claim_require_ttl() {
  local raw="${ICHY_CLAIM_TTL_SECONDS:-1800}"
  if [[ "$raw" =~ ^[0-9]{1,15}$ ]]; then
    CLAIM_TTL=$((10#$raw))
    return 0
  fi
  CLAIM_TTL=1800
  if [[ "${CLAIM_TTL_WARNED:-0}" -eq 0 ]]; then
    CLAIM_TTL_WARNED=1
    printf 'claim: bad ICHY_CLAIM_TTL_SECONDS, using 1800\n' >&2
  fi
  return 0
}

claim_proc_comm() {
  local pid="$1" c=""
  if [[ -r "/proc/$pid/comm" ]]; then
    IFS= read -r c <"/proc/$pid/comm" || true
    printf '%s\n' "$c"
    return 0
  fi
  if command -v ps >/dev/null 2>&1; then
    c="$(ps -p "$pid" -o comm= 2>/dev/null || true)"
    c="${c##*/}"
    c="${c#-}"
    set -- $c
    c="${1:-}"
    printf '%s\n' "$c"
    return 0
  fi
  return 1
}

claim_proc_ppid() {
  local pid="$1" stat rest ppid=""
  if [[ -r "/proc/$pid/stat" ]]; then
    stat="$(cat "/proc/$pid/stat" 2>/dev/null || true)"
    rest="${stat##*) }"
    set -- $rest
    ppid="${2:-}"
    [[ "$ppid" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$ppid"
    return 0
  fi
  if command -v ps >/dev/null 2>&1; then
    ppid="$(ps -p "$pid" -o ppid= 2>/dev/null | tr -d '[:space:]' || true)"
    [[ "$ppid" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$ppid"
    return 0
  fi
  return 1
}

claim_agent_pid() {
  if [[ "${CLAIM_AGENT_PID_DONE:-0}" -eq 1 ]]; then
    printf '%s\n' "${CLAIM_AGENT_PID_CACHED:-}"
    return 0
  fi
  local pid ppid comm
  pid="$$"
  CLAIM_AGENT_PID_CACHED=""
  CLAIM_AGENT_PID_DONE=1
  while [[ "$pid" =~ ^[0-9]+$ ]] && [[ "$pid" -gt 1 ]]; do
    if ! comm="$(claim_proc_comm "$pid")"; then
      break
    fi
    case "$comm" in
      bash|sh|dash|ash|ksh|zsh|busybox)
        if ! ppid="$(claim_proc_ppid "$pid")"; then
          break
        fi
        if [[ "$ppid" == "$pid" ]]; then
          break
        fi
        pid="$ppid"
        ;;
      "")
        break
        ;;
      *)
        if [[ "$pid" == "$$" ]]; then
          break
        fi
        CLAIM_AGENT_PID_CACHED="$pid"
        break
        ;;
    esac
  done
  printf '%s\n' "$CLAIM_AGENT_PID_CACHED"
}

claim_reset_fields() {
  CLAIM_HOST=""
  CLAIM_OWNER=""
  CLAIM_PID=""
  CLAIM_STARTED=""
  CLAIM_HEARTBEAT=""
  CLAIM_CHILD=""
  CLAIM_HARNESS=""
}

claim_load() {
  local file="$1" line
  claim_reset_fields
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    line="${line%$'\r'}"
    case "$line" in
      host=*) CLAIM_HOST="${line#host=}" ;;
      owner=*) CLAIM_OWNER="${line#owner=}" ;;
      pid=*) CLAIM_PID="${line#pid=}" ;;
      started_at=*) CLAIM_STARTED="${line#started_at=}" ;;
      heartbeat_at=*) CLAIM_HEARTBEAT="${line#heartbeat_at=}" ;;
      child_running=*) CLAIM_CHILD="${line#child_running=}" ;;
      harness=*) CLAIM_HARNESS="${line#harness=}" ;;
    esac
  done <"$file"
  case "$CLAIM_HARNESS" in
    pi | cursor | claude) ;;
    *) CLAIM_HARNESS="" ;;
  esac
}

claim_is_ours() {
  local self agent
  self="$(claim_self_owner)"
  if [[ -n "$self" && "$CLAIM_OWNER" == "$self" ]]; then
    return 0
  fi
  agent="$(claim_agent_pid)"
  [[ -n "$agent" && "$CLAIM_PID" == "$agent" ]] || return 1
  # An old name counts here, or a run could not release its claim after the
  # host was renamed.
  claim_host_relation "$CLAIM_HOST"
  [[ "$CLAIM_RELATION" == self || "$CLAIM_RELATION" == old ]]
}

claim_apply_heartbeat() {
  local now age
  now="$(date +%s)"
  if [[ ! "$CLAIM_HEARTBEAT" =~ ^[0-9]{1,15}$ ]]; then
    CLAIM_STATE="stale"
    return 0
  fi
  if (( now < 10#$CLAIM_HEARTBEAT )); then
    CLAIM_STATE="held"
    return 0
  fi
  age=$((now - 10#$CLAIM_HEARTBEAT))
  if (( age > CLAIM_TTL )); then
    if [[ "$CLAIM_CHILD" == "1" ]]; then
      CLAIM_STATE="held"
    else
      CLAIM_STATE="stale"
    fi
  else
    CLAIM_STATE="held"
  fi
  return 0
}

# Sets CLAIM_STATE to absent, own, held, or stale.
claim_classify() {
  local file="$1"
  claim_require_ttl
  claim_reset_fields
  CLAIM_STATE="absent"
  if [[ ! -e "$file" ]]; then
    return 0
  fi
  if [[ -L "$file" || ! -f "$file" || ! -r "$file" ]]; then
    CLAIM_HOST='?'
    CLAIM_OWNER='?'
    CLAIM_STATE="held"
    return 0
  fi
  claim_load "$file"
  if claim_is_ours; then
    CLAIM_STATE="own"
    return 0
  fi
  claim_host_relation "$CLAIM_HOST"
  if [[ "$CLAIM_RELATION" != other && "$CLAIM_PID" =~ ^[1-9][0-9]*$ ]]; then
    if kill -0 "$CLAIM_PID" 2>/dev/null; then
      CLAIM_STATE="held"
      return 0
    fi
    # Another host may use the old name now, so there a dead pid proves nothing.
    if [[ "$CLAIM_RELATION" == self ]]; then
      CLAIM_STATE="stale"
      return 0
    fi
  fi
  claim_apply_heartbeat
  return 0
}

claim_file_for_sessions() {
  local sessions="$1" slug="$2" parent
  parent="${sessions%/}"
  parent="${parent%/*}"
  printf '%s/claims/%s.claim\n' "$parent" "$slug"
}

claim_slug_ok() {
  local s="$1"
  [[ -n "$s" ]] || return 1
  case "$s" in
    .|..|*/|*\\*|*[[:space:]]*|*[[:cntrl:]]*) return 1 ;;
  esac
  return 0
}

claim_truncate_slug() {
  local s="$1" out="" b o
  local i=0 n=0 len=0 width=0 k=0 co=0
  LC_ALL=C
  len=${#s}
  while [[ "$i" -lt "$len" && "$n" -lt 40 ]]; do
    b="${s:i:1}"
    o=$(printf '%d' "'$b")
    [[ "$o" -ge 0 ]] || o=$((o + 256))
    if [[ "$o" -le 127 ]]; then
      width=1
    elif [[ "$o" -ge 192 && "$o" -le 223 ]]; then
      width=2
    elif [[ "$o" -ge 224 && "$o" -le 239 ]]; then
      width=3
    elif [[ "$o" -ge 240 && "$o" -le 247 ]]; then
      width=4
    else
      break
    fi
    [[ $((i + width)) -le "$len" ]] || break
    k=1
    while [[ "$k" -lt "$width" ]]; do
      co=$(printf '%d' "'${s:i+k:1}")
      [[ "$co" -ge 0 ]] || co=$((co + 256))
      [[ "$co" -ge 128 && "$co" -le 191 ]] || break
      k=$((k + 1))
    done
    [[ "$k" -eq "$width" ]] || break
    out+="${s:i:width}"
    i=$((i + width))
    n=$((n + 1))
  done
  printf '%s' "$out"
}

claim_slug_from_title() {
  local title="$1" slug
  slug="$(
    printf '%s' "$title" |
      tr '[:upper:]' '[:lower:]' |
      tr -s '[:space:]' '-' |
      sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
  )"
  slug="$(claim_truncate_slug "$slug")"
  [[ -n "$slug" ]] || slug="untitled"
  printf '%s\n' "$slug"
}

claim_write() {
  local path="$1" host="$2" owner="$3" pid="$4" started="$5" hb="$6" child="$7" harness="${8:-}"
  local dir ns tmp
  case "$host$owner$pid$started$hb$child$harness" in
    *$'\n'*|*$'\r'*) return 1 ;;
  esac
  dir="$(dirname "$path")"
  ns="$(dirname "$dir")"
  claim_ensure_tmp_dir "$ns" "locks" "claim" || return 1
  tmp="$(mktemp "$ns/tmp/locks/.claim.XXXXXX")" || return 1
  {
    printf 'host=%s\n' "$host"
    printf 'owner=%s\n' "$owner"
    printf 'pid=%s\n' "$pid"
    printf 'started_at=%s\n' "$started"
    printf 'heartbeat_at=%s\n' "$hb"
    printf 'child_running=%s\n' "$child"
    printf 'harness=%s\n' "$harness"
  } >"$tmp" || { rm -f "$tmp"; return 1; }
  chmod 600 "$tmp" || { rm -f "$tmp"; return 1; }
  mv -f "$tmp" "$path" || { rm -f "$tmp"; return 1; }
  return 0
}

claim_ensure_dir() {
  local claims="$1" prefix="$2" parent created=0
  parent="${claims%/*}"
  if [[ -L "$parent" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$parent" >&2
    return 1
  fi
  if [[ ! -d "$parent" ]]; then
    if ! mkdir "$parent" 2>/dev/null; then
      if [[ ! -d "$parent" || -L "$parent" ]]; then
        printf '%s: cannot create %s\n' "$prefix" "$parent" >&2
        return 1
      fi
    else
      chmod 700 "$parent" || return 1
    fi
  fi
  if [[ -L "$claims" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$claims" >&2
    return 1
  fi
  if [[ ! -d "$claims" ]]; then
    if ! mkdir "$claims" 2>/dev/null; then
      if [[ ! -d "$claims" || -L "$claims" ]]; then
        printf '%s: cannot create %s\n' "$prefix" "$claims" >&2
        return 1
      fi
    else
      created=1
    fi
  fi
  if [[ -L "$claims" || ! -d "$claims" ]]; then
    printf '%s: refusing symlink: %s\n' "$prefix" "$claims" >&2
    return 1
  fi
  if [[ "$created" -eq 1 ]]; then
    chmod 700 "$claims" || return 1
  fi
  return 0
}

claim_ensure_tmp_dir() {
  local ns="${1%/}" name="$2" prefix="$3"
  claim_ensure_dir "$ns/tmp" "$prefix" || return 1
  claim_ensure_dir "$ns/tmp/$name" "$prefix" || return 1
  return 0
}

claim_lock_timeout() {
  local raw="$1" fallback="$2" n
  if [[ -z "$raw" ]]; then
    raw="$fallback"
  fi
  if [[ "$raw" =~ ^[0-9]{1,15}$ ]]; then
    n=$((10#$raw))
    if [[ "$n" -ge 1 ]]; then
      printf '%s\n' "$n"
      return 0
    fi
  fi
  if [[ ! "$fallback" =~ ^[0-9]{1,15}$ ]]; then
    return 1
  fi
  n=$((10#$fallback))
  if [[ "$n" -lt 1 ]]; then
    return 1
  fi
  printf 'claim: bad lock timeout, using %s\n' "$n" >&2
  printf '%s\n' "$n"
  return 0
}

claim_dir_age() {
  local p="$1" m="" now
  now="$(date +%s)"
  if ! m="$(stat -c %Y "$p" 2>/dev/null)"; then
    if ! m="$(stat -f %m "$p" 2>/dev/null)"; then
      return 1
    fi
  fi
  [[ "$m" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' $((now - 10#$m))
}

claim_mutex_read() {
  local lockdir="$1" line
  MUTEX_PID=""
  MUTEX_HOST=""
  [[ -f "$lockdir/meta" && ! -L "$lockdir/meta" ]] || return 1
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    line="${line%$'\r'}"
    case "$line" in
      pid=*) MUTEX_PID="${line#pid=}" ;;
      host=*) MUTEX_HOST="${line#host=}" ;;
    esac
  done <"$lockdir/meta"
  return 0
}

claim_mutex_basename_ok() {
  local base="${1##*/}"
  case "$base" in
    num-*.lock|.acquire-*.lock) return 0 ;;
    *) return 1 ;;
  esac
}

claim_mutex_remove() {
  local lockdir="$1" ng=0
  claim_mutex_basename_ok "$lockdir" || return 1
  [[ -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir/meta" "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || return 1
  return 0
}

claim_mutex_stale() {
  local lockdir="$1" age=""
  [[ -d "$lockdir" && ! -L "$lockdir" ]] || return 1
  if ! claim_mutex_read "$lockdir"; then
    age="$(claim_dir_age "$lockdir" 2>/dev/null || true)"
    [[ "$age" =~ ^[0-9]+$ ]] || return 1
    [[ "$age" -ge 2 ]] || return 1
    return 0
  fi
  claim_host_relation "$MUTEX_HOST"
  [[ "$CLAIM_RELATION" == self || "$CLAIM_RELATION" == old ]] || return 1
  [[ "$MUTEX_PID" =~ ^[1-9][0-9]*$ ]] || return 1
  if kill -0 "$MUTEX_PID" 2>/dev/null; then
    return 1
  fi
  if [[ "$CLAIM_RELATION" == old ]]; then
    # Another host may use the old name now, so the lock must also be old.
    claim_require_ttl
    age="$(claim_dir_age "$lockdir" 2>/dev/null || true)"
    [[ "$age" =~ ^[0-9]+$ && "$age" -ge "$CLAIM_TTL" ]] || return 1
  fi
  return 0
}

claim_mutex_create_meta() {
  local lockdir="$1" host="$2"
  # Publish pid before any slower work. Exclusive create so a stealer cannot
  # replace a meta this process just installed.
  ( set -C; printf 'pid=%s\nhost=%s\n' "$$" "$host" >"$lockdir/meta" ) 2>/dev/null
}

# A lock directory is removed only by a process that holds its guard
# (<lockdir>.steal, taken with mkdir). Meta is never moved aside, so a live
# owner's pid is never absent while it holds the lock.
claim_mutex_clear() {
  local lockdir="$1" ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir/meta" "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || true
}

# Removes a lock directory only while it has no meta. A meta written after the
# check makes rmdir fail, so a new owner's pid is never deleted.
claim_mutex_clear_empty() {
  local lockdir="$1" ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  rm -f "$lockdir"/.meta.*
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  rmdir "$lockdir" 2>/dev/null || true
}

# The poll slice is decided once per process, never taken from the environment.
CLAIM_MUTEX_POLL=""
# 50ms slices slept since claim_mutex_acquire began.
CLAIM_MUTEX_SLICES=0

# Wall clock in milliseconds, or nothing when no clock finer than a second is
# available. EPOCHREALTIME (bash 5) needs no fork; GNU date prints %N; BSD date
# leaves "N" in the output and gets nothing. Before bash 5, EPOCHREALTIME is an
# ordinary variable that may come from the environment as a constant, so it is
# read only from bash 5 on.
claim_now_ms() {
  local v=""
  if (( BASH_VERSINFO[0] >= 5 )); then
    v="${EPOCHREALTIME:-}"
  fi
  v="${v//[!0-9]/}"
  if [[ ${#v} -ge 16 ]]; then
    printf '%s\n' "${v:0:${#v}-3}"
    return 0
  fi
  v="$(date +%s%N 2>/dev/null || true)"
  if [[ "$v" =~ ^[0-9]{19,}$ ]]; then
    printf '%s\n' "${v:0:${#v}-6}"
    return 0
  fi
  return 1
}

# One poll slice. Prefer 50ms. sleep 0.05 is not portable, so a failed probe
# uses sleep 1 for the rest of this process. The 50ms slice gives up once
# timeout seconds of wall clock have passed since start_ms, or once the slices
# slept add up to timeout seconds, so a clock that does not move still ends the
# wait. Without a millisecond clock (start_ms empty), whole seconds from
# date +%s can make now - start >= timeout true up to 1s early, so the 50ms
# slice gives up at
# now - start >= timeout + 1 or once the slices slept add up to timeout
# seconds. Both are reached no earlier than timeout seconds of wall clock; the
# slice count only overruns by the time spent between slices. The 1s slice
# keeps now - start >= timeout: each sleep 1 crosses a second, and no sleep
# starts once the deadline is reached.
claim_mutex_wait() {
  local start="$1" timeout="$2" start_ms="${3:-}" now now_ms
  if [[ "$CLAIM_MUTEX_POLL" != "0.05" && "$CLAIM_MUTEX_POLL" != "1" ]]; then
    if sleep 0.05 >/dev/null 2>&1; then
      CLAIM_MUTEX_POLL=0.05
      CLAIM_MUTEX_SLICES=$((CLAIM_MUTEX_SLICES + 1))
      return 0
    fi
    CLAIM_MUTEX_POLL=1
  fi
  if [[ "$CLAIM_MUTEX_POLL" == "0.05" ]]; then
    if [[ -n "$start_ms" ]] && now_ms="$(claim_now_ms)"; then
      if (( now_ms - start_ms >= timeout * 1000 || CLAIM_MUTEX_SLICES * 50 >= timeout * 1000 )); then
        return 1
      fi
    else
      now="$(date +%s)"
      if (( now - start >= timeout + 1 || CLAIM_MUTEX_SLICES * 50 >= timeout * 1000 )); then
        return 1
      fi
    fi
    sleep 0.05
    CLAIM_MUTEX_SLICES=$((CLAIM_MUTEX_SLICES + 1))
    return 0
  fi
  now="$(date +%s)"
  if (( now - start >= timeout )); then
    return 1
  fi
  sleep 1
  return 0
}

# Caller holds the guard. Re-checks staleness under the guard, then clears.
claim_mutex_steal() {
  local lockdir="$1" guard="$1.steal" age="" dead_pid dead_host
  if ! mkdir "$guard" 2>/dev/null; then
    # A guard older than 10 seconds has no live holder; its holder died mid-steal.
    age="$(claim_dir_age "$guard" 2>/dev/null || true)"
    if [[ "$age" =~ ^[0-9]+$ && "$age" -ge 10 ]]; then
      rmdir "$guard" 2>/dev/null || true
    fi
    return 1
  fi
  # The owner can release, and another process can take the lock, between
  # reading the pid and kill -0. So the meta is read again after the pid is
  # known to be dead, and deleted only when it still names that pid: a dead
  # owner cannot release it, and exclusive create prevents a replacement.
  # Checking in the other order would leave a gap before the delete. An empty
  # pid means that the meta disappeared during the check. A lock
  # without meta may be an owner between mkdir and its meta write (whole-second
  # ages can call 1s "2s"), so it is only rmdir'ed and survives a late meta.
  if claim_mutex_read "$lockdir"; then
    if claim_mutex_stale "$lockdir"; then
      dead_pid="$MUTEX_PID"
      dead_host="$MUTEX_HOST"
      if [[ -n "$dead_pid" ]] && claim_mutex_read "$lockdir" &&
        [[ "$MUTEX_PID" == "$dead_pid" && "$MUTEX_HOST" == "$dead_host" ]]; then
        claim_mutex_clear "$lockdir"
      fi
    fi
  elif claim_mutex_stale "$lockdir"; then
    claim_mutex_clear_empty "$lockdir"
  fi
  rmdir "$guard" 2>/dev/null || true
  return 0
}

claim_mutex_acquire() {
  local lockdir="$1" timeout="$2" message="$3"
  local start start_ms
  # Resolve the host before mkdir. Only a directory without meta for two
  # seconds counts as stale, so a slow step between mkdir and meta is avoided.
  claim_resolve_host || return 1
  start="$(date +%s)"
  start_ms="$(claim_now_ms || true)"
  CLAIM_MUTEX_SLICES=0
  while true; do
    if mkdir "$lockdir" 2>/dev/null; then
      if claim_mutex_create_meta "$lockdir" "$CLAIM_HOST_NAME"; then
        CLAIM_MUTEX="$lockdir"
        return 0
      fi
      # No pid was published. The directory may already be gone or belong to
      # another owner whose meta is in it, so only an empty one is removed.
      claim_mutex_clear_empty "$lockdir"
    elif claim_mutex_stale "$lockdir"; then
      if claim_mutex_steal "$lockdir"; then
        continue
      fi
    fi
    if ! claim_mutex_wait "$start" "$timeout" "$start_ms"; then
      printf '%s\n' "$message" >&2
      return 1
    fi
  done
}

claim_mutex_release() {
  local lockdir="${CLAIM_MUTEX:-}"
  CLAIM_MUTEX=""
  if [[ -z "$lockdir" || ! -d "$lockdir" || -L "$lockdir" ]]; then
    return 0
  fi
  claim_mutex_basename_ok "$lockdir" || return 0
  if ! claim_mutex_read "$lockdir"; then
    return 0
  fi
  [[ "$MUTEX_PID" == "$$" ]] || return 0
  claim_mutex_clear "$lockdir"
  return 0
}
