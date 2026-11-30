#!/usr/bin/env bash
# Manage the per-role model settings used by ichy-mode dispatch.
#
#   ichy-models.sh show [--host pi|cursor]
#   ichy-models.sh path [--host pi|cursor]
#   ichy-models.sh host
#   ichy-models.sh get <role> <provider|model|thinking|effort|cursor_model> [--host H]
#   ichy-models.sh set <role> [--provider P] [--model M] [--thinking L|--effort L] [--cursor-model S] [--check] [--host H]
#   ichy-models.sh unset <role> [--host H]
#   ichy-models.sh launch <role> [--host pi|cursor]
#   ichy-models.sh validate [--host H]
#
# Roles: pdm (ichy-mode) / implementer (ichy-execute) /
#        reviewer (ichy-review, ichy-fix, ichy-cleanup)
# Hosts: pi (provider/model/thinking) / cursor (cursor_model). Settings are
#        kept per host; the current host is detected, so a run only ever
#        touches its own host's file.
# Config: ${ICHY_SETUP_CONFIG} if set (explicit file, host-agnostic), else
#         ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models-<host>.conf
#         A legacy pistack/models.conf is migrated to models-pi.conf on first use.
# Host detection: ICHY_SETUP_HOST, then PI_* env (pi), then Cursor env (cursor).
# cursor_model is one Cursor model slug. Empty --cursor-model deletes the key.
#
# Exit: 0 ok / 1 unset (get) / 2 usage or validation error /
#       3 prerequisite missing (pi for --check)
set -euo pipefail

ROLES="pdm implementer reviewer"
FIELDS="provider model thinking cursor_model"
HOSTS="pi cursor"
THINKING_LEVELS="off minimal low medium high xhigh max"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die() {
  printf 'ichy-models: %s\n' "$*" >&2
  exit 2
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

# One-time move of the pre-host config into the pi host file.
migrate_legacy() {
  local base legacy
  base="$(config_dir)"
  legacy="$base/models.conf"
  [[ "$HOST" == "pi" ]] || return 0
  [[ -f "$legacy" ]] || return 0
  [[ -f "$base/models-pi.conf" ]] && return 0
  mv -- "$legacy" "$base/models-pi.conf"
  printf 'ichy-models: migrated %s -> %s/models-pi.conf\n' "$legacy" "$base" >&2
}

config_path() {
  if [[ -n "${ICHY_SETUP_CONFIG:-}" ]]; then
    printf '%s\n' "$ICHY_SETUP_CONFIG"
    return 0
  fi
  migrate_legacy
  printf '%s/models-%s.conf\n' "$(config_dir)" "$HOST"
}

host_path() { # <host>
  printf '%s/models-%s.conf\n' "$(config_dir)" "$1"
}

is_role() {
  case " $ROLES " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

is_field() {
  case " $FIELDS " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

is_thinking() {
  case " $THINKING_LEVELS " in
    *" $1 "*) return 0 ;;
  esac
  return 1
}

# Values come from a shell-like file but are never sourced. Restrict them to a
# safe token set so a hand-edited config cannot smuggle in an argv option.
check_token() { # <value>
  case "$1" in
    -* | *[!A-Za-z0-9._:/@+-]*) return 1 ;;
  esac
  return 0
}

check_thinking() { # <value>
  is_thinking "$1"
}

valid_token() { # <label> <value>
  check_token "$2" || die "$1 has invalid characters: $2"
}

read_value() { # <role> <field>; fails when unset/empty
  local role="$1" field="$2" file line
  file="$(config_path)"
  [[ -r "$file" ]] || return 1
  line="$(grep -E "^${role}_${field}=" "$file" | tail -n 1 || true)"
  [[ -n "$line" ]] || return 1
  line="${line#*=}"
  [[ -n "$line" ]] || return 1
  printf '%s\n' "$line"
}

ensure_file() {
  local file
  file="$(config_path)"
  mkdir -p "$(dirname "$file")"
  if [[ ! -f "$file" ]]; then
    printf '# ichy-setup: role model settings (managed by ichy-models.sh).\n' >"$file"
  fi
}

write_value() { # <role> <field> <value>; an empty value removes the key
  local role="$1" field="$2" value="$3" file dir tmp key
  file="$(config_path)"
  dir="$(dirname "$file")"
  key="${role}_${field}"
  ensure_file
  tmp="$(mktemp "$dir/.models.conf.XXXXXX")"
  {
    grep -v -E "^${key}=" "$file" || true
    if [[ -n "$value" ]]; then
      printf '%s=%s\n' "$key" "$value"
    fi
  } >"$tmp"
  mv -- "$tmp" "$file"
}

launch_line() { # <role>
  local role="$1" p m t line
  p="$(read_value "$role" provider || true)"
  m="$(read_value "$role" model || true)"
  t="$(read_value "$role" thinking || true)"
  line="pi"
  if [[ -n "$p" && -n "$m" ]]; then
    line="$line --provider $p"
  fi
  if [[ -n "$m" ]]; then
    line="$line --model $m"
  fi
  if [[ -n "$t" ]]; then
    line="$line --thinking $t"
  fi
  printf '%s\n' "$line"
}

launch_line_if_safe() {
  local role="$1" p m t c
  p="$(read_value "$role" provider || true)"
  m="$(read_value "$role" model || true)"
  t="$(read_value "$role" thinking || true)"
  c="$(read_value "$role" cursor_model || true)"
  [[ -z "$p" ]] || check_token "$p" || return 1
  [[ -z "$m" ]] || check_token "$m" || return 1
  [[ -z "$t" ]] || check_thinking "$t" || return 1
  [[ -z "$c" ]] || check_token "$c" || return 1
  [[ -z "$p" || -n "$m" ]] || return 1
  launch_line "$role"
}

cmd_show() {
  local file role p m t c line other
  file="$(config_path)"
  printf 'host: %s (detected; override with --host or ICHY_SETUP_HOST)\n' "$HOST"
  printf 'config: %s\n' "$file"
  if [[ -f "$file" ]]; then
    printf 'status: found\n'
  else
    printf 'status: missing (unset roles inherit the parent session)\n'
  fi
  if [[ -z "${ICHY_SETUP_CONFIG:-}" ]]; then
    for other in $HOSTS; do
      [[ "$other" == "$HOST" ]] && continue
      if [[ -f "$(host_path "$other")" ]]; then
        printf 'other host: %s -> %s\n' "$other" "$(host_path "$other")"
      else
        printf 'other host: %s -> %s (missing)\n' "$other" "$(host_path "$other")"
      fi
    done
  fi
  if [[ "$HOST" == "cursor" ]]; then
    printf '\n[cursor] cursor_model（Task の model）\n'
    for role in $ROLES; do
      c="$(read_value "$role" cursor_model || true)"
      printf '%s %s\n' "$role" "${c:--}"
    done
    printf 'Cursor 優先順位: ICHY_MODE_CURSOR_MODEL > cursor_model > inherit parent\n'
    printf '\n[pi] provider / model / effort（このホストでは使わない）\n'
  else
    printf '\n[pi] provider / model / effort（dispatch.sh の子プロセス）\n'
  fi
  printf '%-12s %-16s %-40s %-8s\n' role provider model effort
  for role in $ROLES; do
    p="$(read_value "$role" provider || true)"
    m="$(read_value "$role" model || true)"
    t="$(read_value "$role" thinking || true)"
    printf '%-12s %-16s %-40s %-8s\n' "$role" "${p:--}" "${m:--}" "${t:--}"
  done
  printf '優先順位: ICHY_MODE_* > ichy-setup のロール設定 > 親の PI_*\n'
  m="$(read_value pdm model || true)"
  if [[ -n "$m" ]]; then
    if line="$(launch_line_if_safe pdm)"; then
      printf 'PdM 起動コマンド: %s\n' "$line"
    else
      printf 'PdM 起動コマンド: skipped (invalid stored value)\n'
    fi
  else
    printf 'PdM: 設定なし（現在のセッション設定を継承）。設定例: ichy-models.sh set pdm --model <provider/model> --thinking <level>\n'
  fi
  if [[ "$HOST" != "cursor" ]]; then
    printf '\n[cursor] cursor_model（Task の model、このホストでは使わない）\n'
    for role in $ROLES; do
      c="$(read_value "$role" cursor_model || true)"
      printf '%s %s\n' "$role" "${c:--}"
    done
    printf 'Cursor 優先順位: ICHY_MODE_CURSOR_MODEL > cursor_model > inherit parent\n'
  fi
}

cmd_launch() {
  local role host line c
  [[ $# -ge 1 ]] || die "launch needs a role (pdm|implementer|reviewer)"
  role="$1"
  shift
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  host="${HOST_FLAG:-pi}"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --host)
        [[ $# -ge 2 ]] || die "--host needs a value"
        host="$2"
        shift 2
        ;;
      --host=*)
        host="${1#*=}"
        shift
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done
  case "$host" in
    pi | cursor) ;;
    *) die "unknown host: $host (expected: pi cursor)" ;;
  esac
  if ! line="$(launch_line_if_safe "$role")"; then
    die "invalid stored value for $role"
  fi
  if [[ "$host" == "pi" ]]; then
    printf '%s\n' "$line"
    return 0
  fi
  c="$(read_value "$role" cursor_model || true)"
  if [[ -n "$c" ]]; then
    printf 'cursor-model: %s\n' "$c"
  else
    printf 'cursor-model: inherit\n'
  fi
}

cmd_get() {
  local role field value
  [[ $# -ge 2 ]] || die "get needs <role> <field>"
  role="$1"
  field="$2"
  [[ "$field" == "effort" ]] && field="thinking"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  is_field "$field" || die "unknown field: $field (expected: $FIELDS)"
  if ! value="$(read_value "$role" "$field")"; then
    exit 1
  fi
  if [[ "$field" == "thinking" ]]; then
    check_thinking "$value" || die "invalid ${role}_thinking: $value"
  else
    check_token "$value" || die "invalid ${role}_${field}: $value"
  fi
  printf '%s\n' "$value"
}

cmd_set() {
  local role p_set m_set t_set c_set p_val m_val t_val c_val check
  local p m t c pi_bin

  [[ $# -ge 1 && "$1" != -* ]] || die "set needs a role (pdm|implementer|reviewer)"
  role="$1"
  shift
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"

  p_set=0
  m_set=0
  t_set=0
  c_set=0
  p_val=""
  m_val=""
  t_val=""
  c_val=""
  check=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --provider)
        [[ $# -ge 2 ]] || die "--provider needs a value"
        p_val="$2"
        p_set=1
        shift 2
        ;;
      --provider=*)
        p_val="${1#*=}"
        p_set=1
        shift
        ;;
      --model)
        [[ $# -ge 2 ]] || die "--model needs a value"
        m_val="$2"
        m_set=1
        shift 2
        ;;
      --model=*)
        m_val="${1#*=}"
        m_set=1
        shift
        ;;
      --thinking | --effort)
        [[ $# -ge 2 ]] || die "$1 needs a value"
        t_val="$2"
        t_set=1
        shift 2
        ;;
      --thinking=* | --effort=*)
        t_val="${1#*=}"
        t_set=1
        shift
        ;;
      --cursor-model)
        [[ $# -ge 2 ]] || die "--cursor-model needs a value"
        c_val="$2"
        c_set=1
        shift 2
        ;;
      --cursor-model=*)
        c_val="${1#*=}"
        c_set=1
        shift
        ;;
      --check)
        check=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done

  [[ $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 || $c_set -eq 1 ]] ||
    die "nothing to set (use --provider / --model / --thinking / --effort / --cursor-model)"

  if [[ $p_set -eq 1 ]]; then p="$p_val"; else p="$(read_value "$role" provider || true)"; fi
  if [[ $m_set -eq 1 ]]; then m="$m_val"; else m="$(read_value "$role" model || true)"; fi
  if [[ $t_set -eq 1 ]]; then t="$t_val"; else t="$(read_value "$role" thinking || true)"; fi
  if [[ $c_set -eq 1 ]]; then c="$c_val"; else c="$(read_value "$role" cursor_model || true)"; fi

  [[ -z "$p" ]] || valid_token "provider" "$p"
  [[ -z "$m" ]] || valid_token "model" "$m"
  [[ -z "$t" ]] || check_thinking "$t" || die "invalid effort: $t (expected: $THINKING_LEVELS)"
  [[ -z "$c" ]] || valid_token "cursor_model" "$c"
  [[ -z "$p" || -n "$m" ]] || die "provider requires model (pi: --provider needs --model)"

  if [[ $check -eq 1 ]]; then
    [[ -n "$m" ]] || die "--check needs a model"
    pi_bin="${ICHY_PI:-pi}"
    if ! command -v "$pi_bin" >/dev/null 2>&1; then
      printf 'ichy-models: pi not found for --check (set ICHY_PI)\n' >&2
      exit 3
    fi
    if ! "$pi_bin" --list-models 2>/dev/null |
      awk -v p="$p" -v m="$m" 'NR > 1 && $2 == m && (p == "" || $1 == p) { found = 1 } END { exit(found ? 0 : 1) }'; then
      die "model not found in pi --list-models: ${p:+$p/}$m"
    fi
  fi

  if [[ "$HOST" == "cursor" && ( $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 ) ]]; then
    printf 'ichy-models: note: provider/model/thinking are not used on the cursor host (use --cursor-model)\n' >&2
  fi
  if [[ "$HOST" == "pi" && $c_set -eq 1 ]]; then
    printf 'ichy-models: note: cursor_model is only read on the cursor host\n' >&2
  fi

  if [[ $p_set -eq 1 ]]; then write_value "$role" provider "$p"; fi
  if [[ $m_set -eq 1 ]]; then write_value "$role" model "$m"; fi
  if [[ $t_set -eq 1 ]]; then write_value "$role" thinking "$t"; fi
  if [[ $c_set -eq 1 ]]; then write_value "$role" cursor_model "$c"; fi

  printf 'updated %s: provider=%s model=%s effort=%s cursor_model=%s\n' \
    "$role" "${p:--}" "${m:--}" "${t:--}" "${c:--}"
}

cmd_unset() {
  local role file dir tmp
  [[ $# -ge 1 ]] || die "unset needs a role (pdm|implementer|reviewer)"
  role="$1"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  file="$(config_path)"
  if [[ ! -f "$file" ]]; then
    printf 'no settings: %s\n' "$file"
    return 0
  fi
  dir="$(dirname "$file")"
  tmp="$(mktemp "$dir/.models.conf.XXXXXX")"
  grep -v -E "^${role}_(provider|model|thinking|cursor_model)=" "$file" >"$tmp" || true
  mv -- "$tmp" "$file"
  printf 'cleared %s: %s\n' "$role" "$file"
}

validate_file() { # <file>
  local file role p m t c errors
  file="$1"
  if [[ ! -f "$file" ]]; then
    printf 'no config: %s\n' "$file"
    return 0
  fi
  errors=0
  for role in $ROLES; do
    p="$(read_value "$role" provider || true)"
    m="$(read_value "$role" model || true)"
    t="$(read_value "$role" thinking || true)"
    c="$(read_value "$role" cursor_model || true)"
    if [[ -n "$p" ]] && ! check_token "$p"; then
      printf 'invalid %s_provider: %s\n' "$role" "$p" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$m" ]] && ! check_token "$m"; then
      printf 'invalid %s_model: %s\n' "$role" "$m" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$t" ]] && ! check_thinking "$t"; then
      printf 'invalid %s_thinking: %s\n' "$role" "$t" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$c" ]] && ! check_token "$c"; then
      printf 'invalid %s_cursor_model: %s\n' "$role" "$c" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$p" && -z "$m" ]]; then
      printf 'invalid %s: provider without model\n' "$role" >&2
      errors=$((errors + 1))
    fi
  done
  [[ $errors -eq 0 ]] || return 2
  printf 'ok: %s\n' "$file"
}

cmd_validate() {
  local errors=0 other
  [[ -n "${ICHY_SETUP_CONFIG:-}" ]] || for other in $HOSTS; do
    validate_file "$(host_path "$other")" || errors=$((errors + 1))
  done
  if [[ -n "${ICHY_SETUP_CONFIG:-}" ]]; then
    validate_file "$(config_path)" || errors=$((errors + 1))
  fi
  [[ $errors -eq 0 ]] || exit 2
}

# --host <pi|cursor> may appear anywhere; it only overrides detection.
HOST_ARGS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --host)
      [[ $# -ge 2 ]] || die "--host needs a value (pi|cursor)"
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

HOST_FLAG="${ICHY_SETUP_HOST:-}"
HOST="$(detect_host)"
is_host "$HOST" || die "unknown host: $HOST (expected: $HOSTS)"

cmd="${1:-}"
if [[ $# -gt 0 ]]; then shift; fi
case "$cmd" in
  show) cmd_show ;;
  path) config_path ;;
  host) printf '%s\n' "$HOST" ;;
  get) cmd_get "$@" ;;
  set) cmd_set "$@" ;;
  unset) cmd_unset "$@" ;;
  launch) cmd_launch "$@" ;;
  validate) cmd_validate ;;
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
