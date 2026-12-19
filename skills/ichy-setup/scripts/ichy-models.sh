#!/usr/bin/env bash
# Manage the per-role model settings used by ichy-mode dispatch.
#
#   ichy-models.sh show [--host pi|cursor|claude]
#   ichy-models.sh path [--host pi|cursor|claude]
#   ichy-models.sh host
#   ichy-models.sh get <role> <provider|model|thinking|effort|cursor_model|claude_model|fallback|pool|cursor_pool|claude_pool|strength_min|strength_max> [--host H]
#   ichy-models.sh set <role> [--provider P] [--model M] [--thinking L|--effort L] [--cursor-model S] [--cursor-pool LIST] [--claude-model S] [--claude-pool LIST] [--fallback LIST] [--pool LIST] [--strength-min L] [--strength-max L] [--inherit] [--check] [--host H]
#   ichy-models.sh unset <role> [--host H]
#   ichy-models.sh launch <role> [--host pi|cursor|claude]
#   ichy-models.sh range <role> [--host pi|cursor|claude]
#   ichy-models.sh validate [--host H]
#   ichy-models.sh candidates [--name N] [--provider P] [--annotate] [--host H]
#
# Roles: pdm (ichy-mode) / implementer (ichy-execute, ichy-fix) /
#        reviewer (ichy-review) / techlead (ichy-retrospective) / staff (ichy-cleanup)
# One file, three sections. [pi] holds provider/model/thinking/fallback.
# [cursor] holds cursor_model, [claude] holds claude_model. get and set follow
# the field, not the detected host. The detected host labels show and launch,
# prints a note when provider/model/thinking is written on cursor or claude, and
# rejects a host model slug that targets another host's section: pass --host
# <cursor|claude> to write it, or run set on that host.
# Config: ${ICHY_SETUP_CONFIG} if set, else
#         ${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf
#         A headerless file puts *_cursor_model in [cursor], *_claude_model in
#         [claude], and other keys in [pi].
#         models-pi.conf and models-cursor.conf are folded into models.conf once.
# Host detection: ICHY_SETUP_HOST, then PI_* env (pi), then CLAUDECODE
# (claude), then Cursor env (cursor).
# cursor_model and claude_model are one host model slug each. Empty --cursor-model
# or --claude-model deletes the key on the matching host (or when --host names
# that host). A different host exits 2. The value 'inherit' records "use the parent
# session" in the file instead of deleting the key: set --inherit writes
# provider/model/thinking on the pi host, cursor_model on the cursor host, and
# claude_model on the claude host. get treats 'inherit' like an unset key
# (exit 1) so dispatch.sh falls back to the parent, and launch never puts it in
# argv. validate accepts it. A concrete provider still needs a concrete
# model: model=inherit does not satisfy that, and set/validate reject it.
# fallback is the exception: inherit is one list entry, so get prints it and
# exits 0. An unset fallback still exits 1. launch never puts fallback in argv.
# pool is the per-role candidate list on the pi host: provider/model,
# comma-separated, concrete entries only. The model is everything after the
# first /, so an @ is part of the model id; a pool carries no effort. get
# <role> pool, get provider / model / thinking, and launch drop the entries
# `pi --list-models` does not list (order kept); without pi or with a failing
# list they use the stored pool as is. The first entry left is the primary:
# provider / model come from it and thinking is unset. A pool with no entry
# left counts as no pool. set --check does not check pool entries. A role
# without a pool keeps reading the single provider / model / thinking values.
# cursor_pool and claude_pool are the same kind of list on their hosts: Cursor
# or Claude Code model slugs, one per entry. The first entry is the primary, so
# get <role> cursor_model / claude_model print it while the pool exists. get
# <role> cursor_pool|claude_pool prints the stored list as is, so the caller
# can choose an entry. pdm never has a pool.
#
# strength_min / strength_max bound how strong a child role's model may be,
# relative to the PdM model (the baseline). The labels are weaker, same, and
# stronger, in that order. They live in the default section and apply on every
# host. An unset key reads as the role default: reviewer and techlead are
# same..stronger, implementer and staff are weaker..same. get prints the stored
# value or the default and exits 0; pdm has no range (get exits 1, set exits 2).
# set refuses an unknown label, inherit, and a min above the max (counting the
# defaults); an empty value deletes the key. The script holds no strength
# table: the PdM labels each model against the baseline.
# range <role> prints min=, max=, origin= (stored or default), baseline=,
# baseline_effort=, source= (snapshot or none), and apply= (yes or no). The
# baseline is the ichy-mode start snapshot (see pdm-baseline capture in
# ichy-mode). models.conf pdm values are not used. When the snapshot has no
# concrete model, baseline=none and apply=no: the range is not applied.
#
# candidates is pi only. It reads `pi --list-models` (line 1 is the header) and
# prints model names, not invented ids. One name is one line, with the providers
# that offer it on that same line. --provider prints that provider's real model
# ids. --name prints each real candidate as provider and model id. --annotate
# adds a third column to --name: the family of the id (lowercased, the last
# path segment, a leading ~ and claude- removed, . turned into -, and the
# :fast/:slow/:free/:tee and @<n>k suffixes taken out) plus those suffixes.
# That makes two spellings of one model visible without dropping a candidate.
# Cursor and
# Claude Code have no list CLI, so candidates exits 3 there. A missing pi, or a
# failing `pi --list-models`, also exits 3.
# The model name is the model id with a leading ~ removed, the segment after the
# last /, lowercased, and cut at the first @ or :. The name is the first
# hyphen-separated piece, unless that piece is "claude" and the next piece
# contains a letter, in which case the next piece is the name. A trailing
# numeric suffix (digits and dots) is removed only while the remainder still
# has at least three letters.
#
# Exit: 0 ok / 1 unset (get) / 2 usage or validation error /
#       3 prerequisite missing (pi for --check or candidates; no list CLI)
set -euo pipefail

ROLES="pdm implementer reviewer techlead staff"
FIELDS="provider model thinking cursor_model claude_model fallback pool cursor_pool claude_pool strength_min strength_max"
# Strength labels relative to the PdM model, weakest first.
STRENGTH_LABELS="weaker same stronger"
HOSTS="pi cursor claude"
THINKING_LEVELS="off minimal low medium high xhigh max"
# A stored value that means "inherit the parent session".
INHERIT="inherit"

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

config_path() {
  if [[ -n "${ICHY_SETUP_CONFIG:-}" ]]; then
    printf '%s\n' "$ICHY_SETUP_CONFIG"
    return 0
  fi
  migrate_split_files
  printf '%s/models.conf\n' "$(config_dir)"
}

# Fold models-pi.conf / models-cursor.conf into the one sectioned file, then
# delete the split files. Idempotent. Does not run for ICHY_SETUP_CONFIG.
migrate_split_files() {
  local base dest pi_file cursor_file tmp merged
  base="$(config_dir)"
  dest="$base/models.conf"
  pi_file="$base/models-pi.conf"
  cursor_file="$base/models-cursor.conf"
  [[ -f "$pi_file" || -f "$cursor_file" ]] || return 0
  mkdir -p -- "$base"
  tmp="$(mktemp "$base/.models.conf.XXXXXX")"
  if [[ -f "$dest" ]]; then
    cat -- "$dest" >"$tmp"
  else
    printf '%s\n' '# ichy-setup: role model settings (managed by ichy-models.sh).' >"$tmp"
  fi
  if [[ -f "$pi_file" ]]; then
    printf '\n[pi]\n' >>"$tmp"
    cat -- "$pi_file" >>"$tmp"
  fi
  if [[ -f "$cursor_file" ]]; then
    printf '\n[cursor]\n' >>"$tmp"
    cat -- "$cursor_file" >>"$tmp"
  fi
  merged="$(mktemp "$base/.models.conf.XXXXXX")"
  rewrite_file "$tmp" "$merged" "" "" ""
  mv -- "$merged" "$dest"
  rm -f -- "$tmp" "$pi_file" "$cursor_file"
  printf 'ichy-models: migrated host files -> %s\n' "$dest" >&2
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

is_inherit() { # <value>
  [[ "$1" == "$INHERIT" ]]
}

is_strength_field() { # <field>
  [[ "$1" == "strength_min" || "$1" == "strength_max" ]]
}

strength_rank() { # <label>; prints 0, 1, or 2
  case "$1" in
    weaker) printf '0\n' ;;
    same) printf '1\n' ;;
    stronger) printf '2\n' ;;
    *) return 1 ;;
  esac
}

strength_default() { # <role> <strength_min|strength_max>
  case "$1:$2" in
    reviewer:strength_min | techlead:strength_min) printf 'same\n' ;;
    reviewer:strength_max | techlead:strength_max) printf 'stronger\n' ;;
    implementer:strength_min | staff:strength_min) printf 'weaker\n' ;;
    implementer:strength_max | staff:strength_max) printf 'same\n' ;;
    *) return 1 ;;
  esac
}

# The stored label, or the role default. pdm has none.
strength_value() { # <role> <strength_min|strength_max>
  local v
  if v="$(read_value "$1" "$2")"; then
    printf '%s\n' "$v"
    return 0
  fi
  strength_default "$1" "$2"
}

section_of_field() { # <field>
  case "$1" in
    cursor_model | cursor_pool) printf 'cursor\n' ;;
    claude_model | claude_pool) printf 'claude\n' ;;
    *) printf 'pi\n' ;;
  esac
}

# A headerless key lands in the section that owns its field. After a header,
# the key stays in that section even when the field belongs elsewhere.
place_of_key() { # <key> <current-section-or-empty>
  local key="$1" current="$2"
  if [[ -n "$current" ]]; then
    printf '%s\n' "$current"
    return 0
  fi
  case "$key" in
    *_cursor_model | *_cursor_pool) printf 'cursor\n' ;;
    *_claude_model | *_claude_pool) printf 'claude\n' ;;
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

check_thinking() { # <value>
  is_thinking "$1"
}

valid_token() { # <label> <value>
  check_token "$2" || die "$1 has invalid characters: $2"
}

# fallback is provider/model or inherit, comma-separated, in search order.
# Spaces around commas are accepted. An empty piece is invalid.
normalize_fallback() { # <value>; prints the canonical list or returns 1
  local raw="$1" rest entry out=""
  rest="$raw"
  while true; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
    else
      rest=""
    fi
    while [[ "$entry" == [[:space:]]* ]]; do
      entry="${entry#?}"
    done
    while [[ "$entry" == *[[:space:]] ]]; do
      entry="${entry%?}"
    done
    [[ -n "$entry" ]] || return 1
    if [[ "$entry" != "inherit" ]]; then
      [[ "$entry" == */* ]] || return 1
      check_token "${entry%%/*}" || return 1
      check_token "${entry#*/}" || return 1
    fi
    if [[ -n "$out" ]]; then
      out="$out,$entry"
    else
      out="$entry"
    fi
    [[ -n "$rest" ]] || break
  done
  printf '%s\n' "$out"
}

check_fallback() { # <value>
  normalize_fallback "$1" >/dev/null
}

fallback_has_concrete() { # <value>
  local norm rest entry
  [[ -n "$1" ]] || return 1
  norm="$(normalize_fallback "$1")" || return 1
  rest="$norm"
  while true; do
    entry="${rest%%,*}"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
    else
      rest=""
    fi
    if [[ "$entry" != "inherit" ]]; then
      return 0
    fi
    [[ -n "$rest" ]] || break
  done
  return 1
}

fallback_is_inherit_only() { # <value>
  [[ -n "$1" ]] || return 1
  normalize_fallback "$1" >/dev/null || return 1
  if fallback_has_concrete "$1"; then
    return 1
  fi
  return 0
}

# pool is provider/model, comma-separated, in order. The provider is the part
# before the first /, and the model is everything after it: an @ is part of the
# model id, never an effort. Spaces around commas are accepted. An empty piece,
# an entry without a provider or model part, and inherit (it has no provider
# part) are invalid.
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
    [[ -n "$entry" ]] || return 1
    [[ "$entry" == */* ]] || return 1
    [[ -n "${entry%%/*}" && -n "${entry#*/}" ]] || return 1
    check_token "${entry%%/*}" || return 1
    check_token "${entry#*/}" || return 1
    if [[ -n "$out" ]]; then
      out="$out,$entry"
    else
      out="$entry"
    fi
    [[ -n "$rest" ]] || break
  done
  printf '%s\n' "$out"
}

# cursor_pool / claude_pool: comma-separated model slugs, in order (the first is
# the primary). Each piece is one check_token value other than inherit; no empty
# pieces; spaces only around commas are dropped.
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
    [[ -n "$piece" ]] || return 1
    # inherit is a single-field marker, not a pool entry.
    [[ "$piece" != "$INHERIT" ]] || return 1
    check_token "$piece" || return 1
    if [[ -n "$out" ]]; then out="$out,$piece"; else out="$piece"; fi
    [[ -n "$rest" ]] || break
  done
  printf '%s\n' "$out"
}

check_pool() { # <value>
  normalize_pool "$1" >/dev/null
}

# The first pool entry is the pi primary. Prints provider or model. A pool
# carries no effort, so thinking always fails.
pool_primary() { # <pool> <provider|model|thinking>
  local first
  first="${1%%,*}"
  case "$2" in
    provider) printf '%s\n' "${first%%/*}" ;;
    model) printf '%s\n' "${first#*/}" ;;
    *) return 1 ;;
  esac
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

# Read the model list in this shell when any role has a pool, so the command
# substitutions that resolve values share one `pi --list-models` call.
prime_model_list() {
  local role
  for role in $ROLES; do
    if read_value "$role" pool >/dev/null; then
      read_model_list || true
      return 0
    fi
  done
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

# The first entry of a slug list (cursor_pool / claude_pool). Prints it.
slug_list_primary() { # <list>
  printf '%s\n' "${1%%,*}"
}

# The value dispatch and launch use. With a pool, provider / model come from
# its first usable entry and thinking is unset; a pool with no usable entry
# counts as no pool. cursor_model / claude_model come from the first slug of
# cursor_pool / claude_pool. Otherwise they are the stored single values.
resolve_value() { # <role> <field>; fails when unset/empty
  local role="$1" field="$2" pool
  case "$field" in
    pool)
      pool="$(read_value "$role" pool)" || return 1
      # An invalid stored pool is printed as is, so get reports it.
      if ! check_pool "$pool"; then
        printf '%s\n' "$pool"
        return 0
      fi
      usable_pool "$pool"
      return
      ;;
    provider | model | thinking)
      if pool="$(read_value "$role" pool)"; then
        # An invalid stored pool keeps its raw first entry, so the caller's
        # token check reports it. A valid pool with no usable entry is no pool.
        if ! check_pool "$pool" || pool="$(usable_pool "$pool")"; then
          pool_primary "$pool" "$field" || return 1
          return 0
        fi
      fi
      ;;
    cursor_model | claude_model)
      if pool="$(read_value "$role" "${field%_model}_pool")"; then
        slug_list_primary "$pool"
        return 0
      fi
      ;;
  esac
  read_value "$role" "$field"
}

read_value() { # <role> <field>; fails when unset/empty
  local role="$1" field="$2" file key section current place line k found
  file="$(config_path)"
  [[ -r "$file" ]] || return 1
  key="${role}_${field}"
  section="$(section_of_field "$field")"
  current=""
  found=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\[(pi|cursor|claude)\][[:space:]]*$ ]]; then
      current="${BASH_REMATCH[1]}"
      continue
    fi
    [[ "$line" =~ ^([A-Za-z0-9_]+)=(.*)$ ]] || continue
    k="${BASH_REMATCH[1]}"
    [[ "$k" == "$key" ]] || continue
    place="$(place_of_key "$k" "$current")"
    [[ "$place" == "$section" ]] || continue
    found="${BASH_REMATCH[2]}"
  done <"$file"
  [[ -n "$found" ]] || return 1
  printf '%s\n' "$found"
}

ensure_file() {
  local file
  file="$(config_path)"
  mkdir -p "$(dirname "$file")"
  if [[ ! -f "$file" ]]; then
    printf '%s\n' '# ichy-setup: role model settings (managed by ichy-models.sh).' >"$file"
  fi
}

# Rewrite src into dst. Drop drop_key from every section. When add_value is
# non-empty, append it in add_section. Last duplicate key in a section wins.
# Comments stay in the section (or the preamble) where they were found.
rewrite_file() { # <src> <dst> <drop_key> <add_section> <add_value>
  local src="$1" dst="$2" drop_key="$3" add_section="$4" add_value="$5"
  local line k place current
  local -a pre_lines=() pi_lines=() cursor_lines=() claude_lines=()
  current=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$line" =~ ^\[(pi|cursor|claude)\][[:space:]]*$ ]]; then
      current="${BASH_REMATCH[1]}"
      continue
    fi
    if [[ "$line" =~ ^([A-Za-z0-9_]+)= ]]; then
      k="${BASH_REMATCH[1]}"
      place="$(place_of_key "$k" "$current")"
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
  done <"$src"

  : >"$dst"
  if [[ ${#pre_lines[@]} -gt 0 ]]; then
    emit_preamble "$dst" "${pre_lines[@]}"
  fi
  if [[ ${#pi_lines[@]} -gt 0 ]]; then
    emit_section "$dst" pi "$drop_key" "$add_section" "$add_value" "${pi_lines[@]}"
  else
    emit_section "$dst" pi "$drop_key" "$add_section" "$add_value"
  fi
  if [[ ${#cursor_lines[@]} -gt 0 ]]; then
    emit_section "$dst" cursor "$drop_key" "$add_section" "$add_value" "${cursor_lines[@]}"
  else
    emit_section "$dst" cursor "$drop_key" "$add_section" "$add_value"
  fi
  if [[ ${#claude_lines[@]} -gt 0 ]]; then
    emit_section "$dst" claude "$drop_key" "$add_section" "$add_value" "${claude_lines[@]}"
  else
    emit_section "$dst" claude "$drop_key" "$add_section" "$add_value"
  fi
}

# Lines are positional arguments. bash 3.2 has no namerefs.
emit_preamble() { # <dst> [line...]
  local dst="$1" line
  shift
  for line in "$@"; do
    printf '%s\n' "$line" >>"$dst"
  done
}

# A repeated key keeps its last line. bash 3.2 has no associative arrays.
emit_section() { # <dst> <name> <drop_key> <add_section> <add_value> [line...]
  local dst="$1" name="$2" drop_key="$3" add_section="$4" add_value="$5"
  local line k rest later
  shift 5
  printf '[%s]\n' "$name" >>"$dst"
  while [[ $# -gt 0 ]]; do
    line="$1"
    shift
    if [[ "$line" =~ ^([A-Za-z0-9_]+)= ]]; then
      k="${BASH_REMATCH[1]}"
      [[ "$k" == "$drop_key" ]] && continue
      later=0
      for rest in "$@"; do
        if [[ "$rest" =~ ^([A-Za-z0-9_]+)= ]]; then
          [[ "${BASH_REMATCH[1]}" == "$k" ]] && later=1
        fi
        [[ "$later" -eq 1 ]] && break
      done
      [[ "$later" -eq 1 ]] && continue
    fi
    printf '%s\n' "$line" >>"$dst"
  done
  if [[ -n "$drop_key" && "$name" == "$add_section" && -n "$add_value" ]]; then
    printf '%s=%s\n' "$drop_key" "$add_value" >>"$dst"
  fi
}

write_value() { # <role> <field> <value>; an empty value removes the key
  local role="$1" field="$2" value="$3" file dir tmp key section
  file="$(config_path)"
  dir="$(dirname "$file")"
  key="${role}_${field}"
  section="$(section_of_field "$field")"
  ensure_file
  tmp="$(mktemp "$dir/.models.conf.XXXXXX")"
  rewrite_file "$file" "$tmp" "$key" "$section" "$value"
  mv -- "$tmp" "$file"
}

launch_line() { # <role>
  local role="$1" p m t line
  p="$(resolve_value "$role" provider || true)"
  m="$(resolve_value "$role" model || true)"
  t="$(resolve_value "$role" thinking || true)"
  # An inherited value is not a concrete value; it never reaches argv.
  if is_inherit "$p"; then p=""; fi
  if is_inherit "$m"; then m=""; fi
  if is_inherit "$t"; then t=""; fi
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
  local role="$1" p m t c d fb pl cpl dpl
  p="$(resolve_value "$role" provider || true)"
  m="$(resolve_value "$role" model || true)"
  t="$(resolve_value "$role" thinking || true)"
  c="$(read_value "$role" cursor_model || true)"
  d="$(read_value "$role" claude_model || true)"
  fb="$(read_value "$role" fallback || true)"
  pl="$(read_value "$role" pool || true)"
  cpl="$(read_value "$role" cursor_pool || true)"
  dpl="$(read_value "$role" claude_pool || true)"
  if [[ -n "$p" ]] && ! is_inherit "$p"; then check_token "$p" || return 1; fi
  if [[ -n "$m" ]] && ! is_inherit "$m"; then check_token "$m" || return 1; fi
  if [[ -n "$t" ]] && ! is_inherit "$t"; then check_thinking "$t" || return 1; fi
  if [[ -n "$c" ]] && ! is_inherit "$c"; then check_token "$c" || return 1; fi
  if [[ -n "$d" ]] && ! is_inherit "$d"; then check_token "$d" || return 1; fi
  if [[ -n "$fb" ]] && ! check_fallback "$fb"; then return 1; fi
  if [[ -n "$pl" ]] && ! check_pool "$pl"; then return 1; fi
  if [[ -n "$cpl" ]] && ! normalize_slug_list "$cpl" >/dev/null; then return 1; fi
  if [[ -n "$dpl" ]] && ! normalize_slug_list "$dpl" >/dev/null; then return 1; fi
  if [[ -n "$p" ]] && ! is_inherit "$p" && { [[ -z "$m" ]] || is_inherit "$m"; }; then return 1; fi
  launch_line "$role"
}

show_pi_section() {
  local label role p m t fb pl
  label="$1"
  printf '\n[pi] provider / model / effort（%s）\n' "$label"
  printf '%-12s %-16s %-40s %-8s\n' role provider model effort
  for role in $ROLES; do
    p="$(resolve_value "$role" provider || true)"
    m="$(resolve_value "$role" model || true)"
    t="$(resolve_value "$role" thinking || true)"
    printf '%-12s %-16s %-40s %-8s\n' "$role" "${p:--}" "${m:--}" "${t:--}"
  done
  printf '優先順位: ICHY_MODE_* > ichy-setup のロール設定 > 親の PI_*\n'
  printf 'pool（候補の列。先頭が一次。未設定は -）\n'
  for role in $ROLES; do
    pl="$(read_value "$role" pool || true)"
    printf '%-12s %s\n' "$role" "${pl:--}"
  done
  printf 'fallback（利用上限の代替。未設定は -）\n'
  for role in $ROLES; do
    fb="$(read_value "$role" fallback || true)"
    printf '%-12s %s\n' "$role" "${fb:--}"
  done
}

show_slug_section() { # <section> <field> <env-name> <label> [<pool-field>]
  local section="$1" field="$2" env_name="$3" label="$4" pool_field="${5:-}" role value
  printf '\n[%s] %s（Task の model、%s）\n' "$section" "$field" "$label"
  for role in $ROLES; do
    value="$(resolve_value "$role" "$field" || true)"
    printf '%s %s\n' "$role" "${value:--}"
  done
  printf '%s 優先順位: %s > %s > inherit parent\n' "$section" "$env_name" "$field"
  if [[ -n "$pool_field" ]]; then
    printf '%s pool（%s の候補の列。先頭が一次。未設定は -）\n' "$section" "$pool_field"
    for role in $ROLES; do
      value="$(read_value "$role" "$pool_field" || true)"
      printf '%-12s %s\n' "$role" "${value:--}"
    done
  fi
}

# 検出ホストが slug を使うホストのときの PdM 案内。pi の --model 例を出さない。
show_pdm_slug_line() { # <section>
  local section="$1" field value
  if [[ "$section" == "cursor" ]]; then
    field="cursor_model"
  else
    field="claude_model"
  fi
  value="$(read_value pdm "$field" || true)"
  if is_inherit "$value" || [[ -z "$value" ]]; then
    printf 'PdM: %s-model: inherit（未設定も親のモデルを継承する）\n' "$section"
    return 0
  fi
  if check_token "$value"; then
    printf 'PdM: %s-model: %s\n' "$section" "$value"
  else
    printf 'PdM: %s-model: skipped (invalid stored value)\n' "$section"
  fi
}

cmd_show() {
  local file role m line
  file="$(config_path)"
  printf 'host: %s (detected; override with --host or ICHY_SETUP_HOST)\n' "$HOST"
  printf 'config: %s\n' "$file"
  if [[ -f "$file" ]]; then
    printf 'status: found\n'
  else
    printf 'status: missing (unset roles inherit the parent session)\n'
  fi
  prime_model_list
  case "$HOST" in
    cursor)
      show_slug_section cursor cursor_model ICHY_MODE_CURSOR_MODEL 'このホストで使う' cursor_pool
      show_pi_section 'このホストでは使わない'
      show_slug_section claude claude_model ICHY_MODE_CLAUDE_MODEL 'このホストでは使わない' claude_pool
      ;;
    claude)
      show_slug_section claude claude_model ICHY_MODE_CLAUDE_MODEL 'このホストで使う' claude_pool
      show_pi_section 'このホストでは使わない'
      show_slug_section cursor cursor_model ICHY_MODE_CURSOR_MODEL 'このホストでは使わない' cursor_pool
      ;;
    *)
      show_pi_section 'dispatch.sh の子プロセス'
      show_slug_section cursor cursor_model ICHY_MODE_CURSOR_MODEL 'このホストでは使わない' cursor_pool
      show_slug_section claude claude_model ICHY_MODE_CLAUDE_MODEL 'このホストでは使わない' claude_pool
      ;;
  esac
  show_strength_section
  # pi 以外は slug で PdM を起動するので、pi の --model 例を出さない。
  if [[ "$HOST" == "cursor" || "$HOST" == "claude" ]]; then
    show_pdm_slug_line "$HOST"
    return 0
  fi
  m="$(read_value pdm model || true)"
  if is_inherit "$m"; then
    printf 'PdM: 親を継承（pdm_model=inherit を記録済み、現在のセッション設定を使う）\n'
  elif [[ -n "$m" ]]; then
    if line="$(launch_line_if_safe pdm)"; then
      printf 'PdM 起動コマンド: %s\n' "$line"
    else
      printf 'PdM 起動コマンド: skipped (invalid stored value)\n'
    fi
  else
    printf 'PdM: 設定なし（現在のセッション設定を継承）。設定例: ichy-models.sh set pdm --model <provider/model> --thinking <level>\n'
  fi
}

cmd_launch() {
  local role host line c d
  [[ $# -ge 1 ]] || die "launch needs a role (pdm|implementer|reviewer|techlead|staff)"
  role="$1"
  shift
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  host="$HOST"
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
    pi | cursor | claude) ;;
    *) die "unknown host: $host (expected: pi cursor claude)" ;;
  esac
  if read_value "$role" pool >/dev/null; then read_model_list || true; fi
  if ! line="$(launch_line_if_safe "$role")"; then
    die "invalid stored value for $role"
  fi
  if [[ "$host" == "pi" ]]; then
    printf '%s\n' "$line"
    return 0
  fi
  if [[ "$host" == "claude" ]]; then
    d="$(resolve_value "$role" claude_model || true)"
    if [[ -n "$d" ]]; then
      printf 'claude-model: %s\n' "$d"
    else
      printf 'claude-model: inherit\n'
    fi
    return 0
  fi
  c="$(resolve_value "$role" cursor_model || true)"
  if [[ -n "$c" ]]; then
    printf 'cursor-model: %s\n' "$c"
  else
    printf 'cursor-model: inherit\n'
  fi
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

pdm_baseline_from_env() {
  local b
  b="${ICHY_MODE_PDM_BASELINE:-}"
  [[ -n "$b" ]] || return 1
  is_inherit "$b" && return 1
  [[ "$b" == none ]] && return 1
  check_token "$b" || return 1
  printf 'baseline=%s\n' "$b"
  if [[ -n "${ICHY_MODE_PDM_BASELINE_EFFORT:-}" ]] && is_thinking "${ICHY_MODE_PDM_BASELINE_EFFORT}"; then
    printf 'effort=%s\n' "${ICHY_MODE_PDM_BASELINE_EFFORT}"
  else
    printf 'effort=\n'
  fi
}

pdm_baseline_lookup() {
  if pdm_baseline_read_file >/dev/null 2>&1; then
    pdm_baseline_read_file
    return 0
  fi
  pdm_baseline_from_env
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
      if [[ -n "$slug" ]] && ! is_inherit "$slug" && check_token "$slug"; then
        printf '%s' "$slug"
        return 0
      fi
      ;;
  esac
  return 1
}

session_pdm_effort_for_capture() {
  local slug="$1" e effort_sh
  case "$HOST" in
    pi)
      e="${PI_REASONING_LEVEL:-}"
      if [[ -n "$e" ]] && is_thinking "$e"; then
        printf '%s' "$e"
      fi
      ;;
    cursor)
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
  esac
}

pdm_baseline_capture_to_file() {
  local slug="" baseline effort path tmp
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --slug)
        [[ $# -ge 2 ]] || die "pdm-baseline capture: --slug needs a value"
        slug="$2"; shift 2 ;;
      *) die "pdm-baseline capture: unknown option: $1" ;;
    esac
  done
  if ! path="$(pdm_baseline_capture_path)"; then
    die "pdm-baseline capture: not in a git repository (set ICHY_PDM_BASELINE_REPO)"
  fi
  tmp="${path}.tmp.$$"
  if baseline="$(session_pdm_model_for_capture "$slug")"; then
    effort="$(session_pdm_effort_for_capture "$slug")"
    {
      printf 'baseline=%s\n' "$baseline"
      printf 'effort=%s\n' "${effort:-}"
    } >"$tmp"
    apply=yes
  else
    printf 'baseline=none\neffort=\n' >"$tmp"
    apply=no
    baseline=none
    effort=""
  fi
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
  if [[ -n "${ICHY_MODE_PDM_BASELINE:-}" ]] && ! is_inherit "${ICHY_MODE_PDM_BASELINE}" &&
    [[ "${ICHY_MODE_PDM_BASELINE}" != none ]] && check_token "${ICHY_MODE_PDM_BASELINE}"; then
    printf '%s\tsnapshot\n' "${ICHY_MODE_PDM_BASELINE}"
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
  if [[ -n "${ICHY_MODE_PDM_BASELINE_EFFORT:-}" ]] && is_thinking "${ICHY_MODE_PDM_BASELINE_EFFORT}"; then
    printf '%s\n' "${ICHY_MODE_PDM_BASELINE_EFFORT}"
    return 0
  fi
  return 0
}

cmd_range() {
  local role smin smax origin line baseline source apply beffort
  [[ $# -ge 1 ]] || die "range needs a role (implementer|reviewer|techlead|staff)"
  role="$1"
  shift
  [[ $# -eq 0 ]] || die "unknown option: $1"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  [[ "$role" != "pdm" ]] || die "pdm has no strength range (the PdM model is the baseline)"
  smin="$(strength_value "$role" strength_min)"
  smax="$(strength_value "$role" strength_max)"
  strength_rank "$smin" >/dev/null || die "invalid ${role}_strength_min: $smin"
  strength_rank "$smax" >/dev/null || die "invalid ${role}_strength_max: $smax"
  [[ "$(strength_rank "$smin")" -le "$(strength_rank "$smax")" ]] ||
    die "invalid $role: strength min above max ($smin..$smax)"
  origin=default
  if read_value "$role" strength_min >/dev/null || read_value "$role" strength_max >/dev/null; then
    origin=stored
  fi
  line="$(strength_baseline)"
  baseline="${line%%$'\t'*}"
  source="${line#*$'\t'}"
  apply=yes
  [[ "$source" != "none" ]] || apply=no
  beffort="$(strength_baseline_effort || true)"
  printf 'min=%s\nmax=%s\norigin=%s\nbaseline=%s\nbaseline_effort=%s\nsource=%s\napply=%s\n' \
    "$smin" "$smax" "$origin" "$baseline" "${beffort:-}" "$source" "$apply"
}

show_strength_section() {
  local role smin smax mark line
  printf '\nstrength（PdM のモデルを基準にした強さの幅。weaker < same < stronger。全ホスト共通）\n'
  for role in $ROLES; do
    [[ "$role" != "pdm" ]] || continue
    smin="$(strength_value "$role" strength_min)"
    smax="$(strength_value "$role" strength_max)"
    mark="default"
    if read_value "$role" strength_min >/dev/null || read_value "$role" strength_max >/dev/null; then
      mark="stored"
    fi
    printf '%-12s %s..%s (%s)\n' "$role" "$smin" "$smax" "$mark"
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

cmd_get() {
  local role field value
  [[ $# -ge 2 ]] || die "get needs <role> <field>"
  role="$1"
  field="$2"
  [[ "$field" == "effort" ]] && field="thinking"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  is_field "$field" || die "unknown field: $field (expected: $FIELDS)"
  if is_strength_field "$field"; then
    [[ "$role" != "pdm" ]] || exit 1
    value="$(strength_value "$role" "$field")" || exit 1
    strength_rank "$value" >/dev/null || die "invalid ${role}_${field}: $value"
    printf '%s\n' "$value"
    return 0
  fi
  case "$field" in
    pool | provider | model | thinking)
      if read_value "$role" pool >/dev/null; then read_model_list || true; fi
      ;;
  esac
  if ! value="$(resolve_value "$role" "$field")"; then
    exit 1
  fi
  # An inherit marker resolves to the parent, exactly like an absent key.
  # fallback keeps inherit: it is one entry in the candidate list.
  if is_inherit "$value" && [[ "$field" != "fallback" ]]; then
    exit 1
  fi
  if [[ "$field" == "thinking" ]]; then
    check_thinking "$value" || die "invalid ${role}_thinking: $value"
  elif [[ "$field" == "fallback" ]]; then
    check_fallback "$value" || die "invalid ${role}_fallback: $value"
  elif [[ "$field" == "pool" ]]; then
    check_pool "$value" || die "invalid ${role}_pool: $value"
  elif [[ "$field" == "cursor_pool" || "$field" == "claude_pool" ]]; then
    normalize_slug_list "$value" >/dev/null || die "invalid ${role}_${field}: $value"
  else
    check_token "$value" || die "invalid ${role}_${field}: $value"
  fi
  printf '%s\n' "$value"
}

cmd_set() {
  local role p_set m_set t_set c_set d_set f_set i_set p_val m_val t_val c_val d_val f_val check
  local cp_set=0 cp_val="" cp=""
  local clp_set=0 clp_val="" clp=""
  local p m t c d f pl cpl dpl pi_bin check_provider fb_norm fb_rest fb_entry fb_prov fb_model
  local need_pi concrete_model concrete_fb pl_set pl_val
  local smin_set=0 smin_val="" smax_set=0 smax_val="" smin smax

  [[ $# -ge 1 && "$1" != -* ]] || die "set needs a role (pdm|implementer|reviewer|techlead|staff)"
  role="$1"
  shift
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"

  p_set=0
  m_set=0
  t_set=0
  c_set=0
  d_set=0
  f_set=0
  i_set=0
  pl_set=0
  p_val=""
  m_val=""
  t_val=""
  c_val=""
  d_val=""
  f_val=""
  pl_val=""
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
      --cursor-pool)
        [[ $# -ge 2 ]] || die "--cursor-pool needs a value"
        cp_val="$2"
        cp_set=1
        shift 2
        ;;
      --cursor-pool=*)
        cp_val="${1#*=}"
        cp_set=1
        shift
        ;;
      --claude-pool)
        [[ $# -ge 2 ]] || die "--claude-pool needs a value"
        clp_val="$2"
        clp_set=1
        shift 2
        ;;
      --claude-pool=*)
        clp_val="${1#*=}"
        clp_set=1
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
      --claude-model)
        [[ $# -ge 2 ]] || die "--claude-model needs a value"
        d_val="$2"
        d_set=1
        shift 2
        ;;
      --claude-model=*)
        d_val="${1#*=}"
        d_set=1
        shift
        ;;
      --fallback)
        [[ $# -ge 2 ]] || die "--fallback needs a value"
        f_val="$2"
        f_set=1
        shift 2
        ;;
      --fallback=*)
        f_val="${1#*=}"
        f_set=1
        shift
        ;;
      --pool)
        [[ $# -ge 2 ]] || die "--pool needs a value"
        pl_val="$2"
        pl_set=1
        shift 2
        ;;
      --pool=*)
        pl_val="${1#*=}"
        pl_set=1
        shift
        ;;
      --strength-min)
        [[ $# -ge 2 ]] || die "--strength-min needs a value"
        smin_val="$2"
        smin_set=1
        shift 2
        ;;
      --strength-min=*)
        smin_val="${1#*=}"
        smin_set=1
        shift
        ;;
      --strength-max)
        [[ $# -ge 2 ]] || die "--strength-max needs a value"
        smax_val="$2"
        smax_set=1
        shift 2
        ;;
      --strength-max=*)
        smax_val="${1#*=}"
        smax_set=1
        shift
        ;;
      --inherit)
        i_set=1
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

  [[ $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 || $c_set -eq 1 || $d_set -eq 1 || $f_set -eq 1 || $pl_set -eq 1 || $i_set -eq 1 || $cp_set -eq 1 || $clp_set -eq 1 || $smin_set -eq 1 || $smax_set -eq 1 ]] ||
    die "nothing to set (use --provider / --model / --thinking / --effort / --cursor-model / --cursor-pool / --claude-model / --claude-pool / --fallback / --pool / --strength-min / --strength-max / --inherit)"
  # The range is relative to the PdM model, so pdm itself has none.
  if [[ "$role" == "pdm" && ( $smin_set -eq 1 || $smax_set -eq 1 ) ]]; then
    die "pdm has no strength range (the PdM model is the baseline)"
  fi
  if [[ $smin_set -eq 1 && -n "$smin_val" ]]; then
    strength_rank "$smin_val" >/dev/null || die "invalid strength: $smin_val (expected: $STRENGTH_LABELS)"
  fi
  if [[ $smax_set -eq 1 && -n "$smax_val" ]]; then
    strength_rank "$smax_val" >/dev/null || die "invalid strength: $smax_val (expected: $STRENGTH_LABELS)"
  fi
  if [[ $smin_set -eq 1 || $smax_set -eq 1 ]]; then
    if [[ $smin_set -eq 1 && -n "$smin_val" ]]; then smin="$smin_val"; elif [[ $smin_set -eq 1 ]]; then smin="$(strength_default "$role" strength_min)"; else smin="$(strength_value "$role" strength_min)"; fi
    if [[ $smax_set -eq 1 && -n "$smax_val" ]]; then smax="$smax_val"; elif [[ $smax_set -eq 1 ]]; then smax="$(strength_default "$role" strength_max)"; else smax="$(strength_value "$role" strength_max)"; fi
    strength_rank "$smin" >/dev/null || die "invalid stored ${role}_strength_min: $smin"
    strength_rank "$smax" >/dev/null || die "invalid stored ${role}_strength_max: $smax"
    [[ "$(strength_rank "$smin")" -le "$(strength_rank "$smax")" ]] ||
      die "strength min ($smin) is above max ($smax)"
  fi
  # pdm cannot change mid-run, so it never has a pool (ichy-setup: the four child roles only).
  if [[ "$role" == "pdm" && ( $pl_set -eq 1 || $cp_set -eq 1 || $clp_set -eq 1 ) ]]; then
    die "pdm has no pool (use --model / --cursor-model / --claude-model for the parent)"
  fi
  if [[ $cp_set -eq 1 && -n "$cp_val" ]]; then
    cp="$(normalize_slug_list "$cp_val")" || die "invalid cursor pool: $cp_val"
  fi
  if [[ $clp_set -eq 1 && -n "$clp_val" ]]; then
    clp="$(normalize_slug_list "$clp_val")" || die "invalid claude pool: $clp_val"
  fi
  if [[ $i_set -eq 1 && ( $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 || $c_set -eq 1 || $d_set -eq 1 || $f_set -eq 1 || $pl_set -eq 1 || $smin_set -eq 1 || $smax_set -eq 1 ) ]]; then
    die "--inherit cannot be combined with field options"
  fi
  if [[ $i_set -eq 1 && $check -eq 1 ]]; then
    die "--inherit has nothing to check (use --check with a concrete model)"
  fi

  # A host model slug is read on one host only. Writing it from another host
  # stores a value that host never reads, so refuse and name the way to write it.
  if [[ $c_set -eq 1 && "$HOST" != "cursor" ]]; then
    die "--cursor-model writes the cursor section, but the selected host is $HOST (pass --host cursor, or run set on the cursor host)"
  fi
  if [[ $d_set -eq 1 && "$HOST" != "claude" ]]; then
    die "--claude-model writes the claude section, but the selected host is $HOST (pass --host claude, or run set on the claude host)"
  fi

  if [[ $p_set -eq 1 ]]; then p="$p_val"; else p="$(read_value "$role" provider || true)"; fi
  if [[ $m_set -eq 1 ]]; then m="$m_val"; else m="$(read_value "$role" model || true)"; fi
  if [[ $t_set -eq 1 ]]; then t="$t_val"; else t="$(read_value "$role" thinking || true)"; fi
  if [[ $c_set -eq 1 ]]; then c="$c_val"; else c="$(read_value "$role" cursor_model || true)"; fi
  if [[ $d_set -eq 1 ]]; then d="$d_val"; else d="$(read_value "$role" claude_model || true)"; fi
  if [[ $f_set -eq 1 ]]; then
    if [[ -n "$f_val" ]]; then
      f="$(normalize_fallback "$f_val")" || die "invalid fallback: $f_val"
    else
      f=""
    fi
  else
    f="$(read_value "$role" fallback || true)"
  fi
  if [[ $pl_set -eq 1 ]]; then
    if [[ -n "$pl_val" ]]; then
      pl="$(normalize_pool "$pl_val")" || die "invalid pool: $pl_val"
    else
      pl=""
    fi
  else
    pl="$(read_value "$role" pool || true)"
  fi

  if [[ -n "$p" ]] && ! is_inherit "$p"; then valid_token "provider" "$p"; fi
  if [[ -n "$m" ]] && ! is_inherit "$m"; then valid_token "model" "$m"; fi
  if [[ -n "$t" ]] && ! is_inherit "$t"; then
    check_thinking "$t" || die "invalid effort: $t (expected: $THINKING_LEVELS)"
  fi
  if [[ -n "$c" ]] && ! is_inherit "$c"; then valid_token "cursor_model" "$c"; fi
  if [[ -n "$d" ]] && ! is_inherit "$d"; then valid_token "claude_model" "$d"; fi
  if [[ -n "$f" ]] && ! check_fallback "$f"; then
    die "invalid fallback: $f"
  fi
  # An inherited provider needs no model: dispatch.sh skips it either way.
  # A concrete provider needs a concrete model. model=inherit is not one.
  if [[ -n "$p" ]] && ! is_inherit "$p" && [[ -z "$m" ]]; then
    die "provider requires model (pi: --provider needs --model)"
  fi
  if [[ -n "$p" ]] && ! is_inherit "$p" && is_inherit "$m"; then
    die "provider requires a concrete model (use --provider inherit to inherit the provider)"
  fi

  if [[ $check -eq 1 ]]; then
    concrete_model=0
    concrete_fb=0
    if [[ -n "$m" ]] && ! is_inherit "$m"; then
      concrete_model=1
    fi
    if [[ -n "$f" ]] && fallback_has_concrete "$f"; then
      concrete_fb=1
    fi
    need_pi=0
    # Pool entries are not checked: an unlisted entry is skipped when the
    # pool is read, so a pool alone satisfies --check.
    if [[ "$concrete_model" -eq 1 || "$concrete_fb" -eq 1 ]]; then
      need_pi=1
    fi
    if [[ "$need_pi" -eq 0 ]]; then
      if [[ -z "$m" && -z "$pl" ]] && ! fallback_is_inherit_only "$f"; then
        die "--check needs a model"
      fi
    else
      pi_bin="${ICHY_PI:-pi}"
      if ! command -v "$pi_bin" >/dev/null 2>&1; then
        printf 'ichy-models: pi not found for --check (set ICHY_PI)\n' >&2
        exit 3
      fi
      if [[ "$concrete_model" -eq 1 ]]; then
        check_provider="$p"
        # An inherited provider places no constraint on the concrete model.
        if is_inherit "$check_provider"; then check_provider=""; fi
        if ! "$pi_bin" --list-models 2>/dev/null |
          awk -v p="$check_provider" -v m="$m" '
            NR > 1 && $2 == m && (p == "" || $1 == p) { found = 1 }
            END { exit(found ? 0 : 1) }
          '; then
          die "model not found in pi --list-models: ${check_provider:+$check_provider/}$m"
        fi
      fi
      if [[ "$concrete_fb" -eq 1 ]]; then
        fb_norm="$(normalize_fallback "$f")"
        fb_rest="$fb_norm"
        while true; do
          fb_entry="${fb_rest%%,*}"
          if [[ "$fb_rest" == *","* ]]; then
            fb_rest="${fb_rest#*,}"
          else
            fb_rest=""
          fi
          if [[ "$fb_entry" != "inherit" ]]; then
            fb_prov="${fb_entry%%/*}"
            fb_model="${fb_entry#*/}"
            if ! "$pi_bin" --list-models 2>/dev/null |
              awk -v p="$fb_prov" -v m="$fb_model" '
                NR > 1 && $1 == p && $2 == m { found = 1 }
                END { exit(found ? 0 : 1) }
              '; then
              die "model not found in pi --list-models: $fb_prov/$fb_model"
            fi
          fi
          [[ -n "$fb_rest" ]] || break
        done
      fi
    fi
  fi

  if [[ "$HOST" == "cursor" && ( $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 ) ]]; then
    printf 'ichy-models: note: provider/model/thinking are not used on the cursor host (use --cursor-model)\n' >&2
  fi
  if [[ "$HOST" == "claude" && ( $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 ) ]]; then
    printf 'ichy-models: note: provider/model/thinking are not used on the claude host (use --claude-model)\n' >&2
  fi
  if [[ "$HOST" != "pi" && $f_set -eq 1 ]]; then
    printf 'ichy-models: note: fallback is not used on the %s host\n' "$HOST" >&2
  fi
  if [[ "$HOST" != "pi" && $pl_set -eq 1 ]]; then
    printf 'ichy-models: note: pool is not used on the %s host\n' "$HOST" >&2
  fi
  if [[ -n "$pl" && ( $p_set -eq 1 || $m_set -eq 1 || $t_set -eq 1 ) ]]; then
    printf 'ichy-models: note: %s has a pool, so provider/model/thinking come from its first entry\n' "$role" >&2
  fi
  if [[ $p_set -eq 1 ]]; then write_value "$role" provider "$p"; fi
  if [[ $pl_set -eq 1 ]]; then write_value "$role" pool "$pl"; fi
  if [[ $m_set -eq 1 ]]; then write_value "$role" model "$m"; fi
  if [[ $t_set -eq 1 ]]; then write_value "$role" thinking "$t"; fi
  if [[ $c_set -eq 1 ]]; then write_value "$role" cursor_model "$c"; fi
  if [[ $cp_set -eq 1 ]]; then write_value "$role" cursor_pool "$cp"; fi
  if [[ $clp_set -eq 1 ]]; then write_value "$role" claude_pool "$clp"; fi
  if [[ $d_set -eq 1 ]]; then write_value "$role" claude_model "$d"; fi
  if [[ $f_set -eq 1 ]]; then write_value "$role" fallback "$f"; fi
  if [[ $smin_set -eq 1 ]]; then write_value "$role" strength_min "$smin_val"; fi
  if [[ $smax_set -eq 1 ]]; then write_value "$role" strength_max "$smax_val"; fi
  if [[ $i_set -eq 1 ]]; then
    # Record the intent in the current host's section only.
    if [[ "$HOST" == "cursor" ]]; then
      write_value "$role" cursor_model "$INHERIT"
    elif [[ "$HOST" == "claude" ]]; then
      write_value "$role" claude_model "$INHERIT"
    else
      write_value "$role" provider "$INHERIT"
      write_value "$role" model "$INHERIT"
      write_value "$role" thinking "$INHERIT"
    fi
  fi

  p="$(read_value "$role" provider || true)"
  m="$(read_value "$role" model || true)"
  t="$(read_value "$role" thinking || true)"
  c="$(read_value "$role" cursor_model || true)"
  d="$(read_value "$role" claude_model || true)"
  f="$(read_value "$role" fallback || true)"
  pl="$(read_value "$role" pool || true)"
  cpl="$(read_value "$role" cursor_pool || true)"
  dpl="$(read_value "$role" claude_pool || true)"
  printf 'updated %s: provider=%s model=%s effort=%s cursor_model=%s claude_model=%s fallback=%s pool=%s cursor_pool=%s claude_pool=%s' \
    "$role" "${p:--}" "${m:--}" "${t:--}" "${c:--}" "${d:--}" "${f:--}" "${pl:--}" "${cpl:--}" "${dpl:--}"
  if [[ "$role" != "pdm" ]]; then
    printf ' strength=%s..%s' "$(strength_value "$role" strength_min)" "$(strength_value "$role" strength_max)"
  fi
  printf '\n'
}

cmd_unset() {
  local role field file
  [[ $# -ge 1 ]] || die "unset needs a role (pdm|implementer|reviewer|techlead|staff)"
  role="$1"
  is_role "$role" || die "unknown role: $role (expected: $ROLES)"
  file="$(config_path)"
  if [[ ! -f "$file" ]]; then
    printf 'no settings: %s\n' "$file"
    return 0
  fi
  for field in provider model thinking cursor_model claude_model fallback pool cursor_pool claude_pool strength_min strength_max; do
    write_value "$role" "$field" ""
  done
  printf 'cleared %s: %s\n' "$role" "$file"
}

validate_file() { # <file>
  local file role p m t c d fb pl cpl dpl errors smin smax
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
    d="$(read_value "$role" claude_model || true)"
    fb="$(read_value "$role" fallback || true)"
    pl="$(read_value "$role" pool || true)"
    cpl="$(read_value "$role" cursor_pool || true)"
    dpl="$(read_value "$role" claude_pool || true)"
    if [[ -n "$p" ]] && ! is_inherit "$p" && ! check_token "$p"; then
      printf 'invalid %s_provider: %s\n' "$role" "$p" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$m" ]] && ! is_inherit "$m" && ! check_token "$m"; then
      printf 'invalid %s_model: %s\n' "$role" "$m" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$t" ]] && ! is_inherit "$t" && ! check_thinking "$t"; then
      printf 'invalid %s_thinking: %s\n' "$role" "$t" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$c" ]] && ! is_inherit "$c" && ! check_token "$c"; then
      printf 'invalid %s_cursor_model: %s\n' "$role" "$c" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$d" ]] && ! is_inherit "$d" && ! check_token "$d"; then
      printf 'invalid %s_claude_model: %s\n' "$role" "$d" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$fb" ]] && ! check_fallback "$fb"; then
      printf 'invalid %s_fallback: %s\n' "$role" "$fb" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$pl" ]] && ! check_pool "$pl"; then
      printf 'invalid %s_pool: %s\n' "$role" "$pl" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$cpl" ]] && ! normalize_slug_list "$cpl" >/dev/null; then
      printf 'invalid %s_cursor_pool: %s\n' "$role" "$cpl" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$dpl" ]] && ! normalize_slug_list "$dpl" >/dev/null; then
      printf 'invalid %s_claude_pool: %s\n' "$role" "$dpl" >&2
      errors=$((errors + 1))
    fi
    if [[ "$role" != "pdm" ]]; then
      smin="$(strength_value "$role" strength_min)"
      smax="$(strength_value "$role" strength_max)"
      if ! strength_rank "$smin" >/dev/null; then
        printf 'invalid %s_strength_min: %s\n' "$role" "$smin" >&2
        errors=$((errors + 1))
      elif ! strength_rank "$smax" >/dev/null; then
        printf 'invalid %s_strength_max: %s\n' "$role" "$smax" >&2
        errors=$((errors + 1))
      elif [[ "$(strength_rank "$smin")" -gt "$(strength_rank "$smax")" ]]; then
        printf 'invalid %s: strength min above max (%s..%s)\n' "$role" "$smin" "$smax" >&2
        errors=$((errors + 1))
      fi
    elif read_value pdm strength_min >/dev/null || read_value pdm strength_max >/dev/null; then
      printf 'invalid pdm: pdm has no strength range\n' >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$p" ]] && ! is_inherit "$p" && [[ -z "$m" ]]; then
      printf 'invalid %s: provider without model\n' "$role" >&2
      errors=$((errors + 1))
    fi
    if [[ -n "$p" ]] && ! is_inherit "$p" && is_inherit "$m"; then
      printf 'invalid %s: provider with inherited model\n' "$role" >&2
      errors=$((errors + 1))
    fi
  done
  [[ $errors -eq 0 ]] || return 2
  printf 'ok: %s\n' "$file"
}

cmd_validate() {
  validate_file "$(config_path)"
}

cmd_candidates() {
  local provider="" name="" name_lc="" annotate=0 pi_bin list_out mode rows
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --provider)
        [[ $# -ge 2 ]] || die "--provider needs a value"
        provider="$2"
        shift 2
        ;;
      --provider=*)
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
    printf 'ichy-models: no model list CLI for %s\n' "$HOST" >&2
    exit 3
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

  rows="$(awk -v want_name="$name_lc" -v want_prov="$provider" -v mode="$mode" -v annotate="$annotate" '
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

# --host <pi|cursor> may appear anywhere; it only overrides detection.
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
case "$cmd" in
  show) cmd_show ;;
  path) config_path ;;
  host) printf '%s\n' "$HOST" ;;
  get) cmd_get "$@" ;;
  set) cmd_set "$@" ;;
  unset) cmd_unset "$@" ;;
  launch) cmd_launch "$@" ;;
  range) cmd_range "$@" ;;
  pdm-baseline) cmd_pdm_baseline "$@" ;;
  validate) cmd_validate ;;
  candidates) cmd_candidates "$@" ;;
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
