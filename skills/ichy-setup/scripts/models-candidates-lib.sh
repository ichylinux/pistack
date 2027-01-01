# Model discovery with the external CLIs.
# Sourced by ichy-models.sh, not executed, and not used alone: it uses the
# constants, die, and HOST of ichy-models.sh and functions of the other
# models-*-lib.sh. Bash 3.2.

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
