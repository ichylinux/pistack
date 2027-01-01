# Entries of the model lists: validation and normalization, the ZDR exclusion,
# and reading the lists.
# Sourced by ichy-models.sh, not executed, and not used alone: it uses the
# constants, die, and HOST of ichy-models.sh and functions of the other
# models-*-lib.sh. Bash 3.2.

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
