# The PdM baseline snapshot and the strength range of each role.
# Sourced by ichy-models.sh, not executed, and not used alone: it uses the
# constants, die, and HOST of ichy-models.sh and functions of the other
# models-*-lib.sh. Bash 3.2.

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
