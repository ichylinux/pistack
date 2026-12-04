# Shared helpers for ichy-adr scripts. Sourced, not executed.
# Bash 3.2. No host-specific behavior.

yaml_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

ascii_lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

is_index_basename() {
  local lower
  lower="$(ascii_lower "$1")"
  [[ "$lower" == "readme.md" ]]
}

valid_segment() {
  local s="$1" lower
  [[ -n "$s" ]] || return 1
  case "$s" in
    */*) return 1 ;;
    *\\*) return 1 ;;
    *[[:space:]]*) return 1 ;;
    .*) return 1 ;;
  esac
  lower="$(ascii_lower "$s")"
  case "$lower" in
    readme | readme.md) return 1 ;;
  esac
  return 0
}

# Lexical path with trailing slashes, empty segments, "." and ".." collapsed.
# Prints the path and returns 0. Returns 1 when any component is a symlink.
# Does not resolve links, so ".." does not walk through one.
adr_safe_path() {
  local input="$1"
  local path="$input"
  local abs=0
  [[ "$path" == /* ]] && abs=1
  while [[ "$path" == */ && ${#path} -gt 1 ]]; do
    path="${path%/}"
  done

  local rest="$path"
  if [[ "$abs" -eq 1 ]]; then
    rest="${path#/}"
  fi

  local -a stack=()
  local n=0
  local part cand top i

  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    case "$rest" in
      */*) rest="${rest#*/}" ;;
      *) rest="" ;;
    esac
    case "$part" in
      '' | .)
        continue
        ;;
      ..)
        if [[ "$n" -gt 0 ]]; then
          top="${stack[$((n - 1))]}"
          if [[ "$top" != ".." ]]; then
            unset "stack[$((n - 1))]"
            n=$((n - 1))
            continue
          fi
        fi
        if [[ "$abs" -eq 1 ]]; then
          continue
        fi
        if [[ "$n" -eq 0 ]]; then
          cand=".."
        else
          cand="${stack[0]}"
          i=1
          while [[ "$i" -lt "$n" ]]; do
            cand="$cand/${stack[$i]}"
            i=$((i + 1))
          done
          cand="$cand/.."
        fi
        [[ -L "$cand" ]] && return 1
        stack[$n]=".."
        n=$((n + 1))
        ;;
      *)
        if [[ "$abs" -eq 1 ]]; then
          if [[ "$n" -eq 0 ]]; then
            cand="/$part"
          else
            cand=""
            i=0
            while [[ "$i" -lt "$n" ]]; do
              cand="$cand/${stack[$i]}"
              i=$((i + 1))
            done
            cand="$cand/$part"
          fi
        else
          if [[ "$n" -eq 0 ]]; then
            cand="$part"
          else
            cand="${stack[0]}"
            i=1
            while [[ "$i" -lt "$n" ]]; do
              cand="$cand/${stack[$i]}"
              i=$((i + 1))
            done
            cand="$cand/$part"
          fi
        fi
        [[ -L "$cand" ]] && return 1
        stack[$n]="$part"
        n=$((n + 1))
        ;;
    esac
  done

  if [[ "$abs" -eq 1 ]]; then
    if [[ "$n" -eq 0 ]]; then
      printf '/\n'
      return 0
    fi
    cand=""
    i=0
    while [[ "$i" -lt "$n" ]]; do
      cand="$cand/${stack[$i]}"
      i=$((i + 1))
    done
    printf '%s\n' "$cand"
    return 0
  fi
  if [[ "$n" -eq 0 ]]; then
    printf '.\n'
    return 0
  fi
  cand="${stack[0]}"
  i=1
  while [[ "$i" -lt "$n" ]]; do
    cand="$cand/${stack[$i]}"
    i=$((i + 1))
  done
  printf '%s\n' "$cand"
}

# Print a symlink-free path, or return 1 after a refusing-symlink message.
adr_require_path() {
  local script="$1" raw="$2" resolved
  if ! resolved="$(adr_safe_path "$raw")"; then
    echo "$script: refusing symlink: $raw" >&2
    return 1
  fi
  printf '%s\n' "$resolved"
}

# Return 1 when an existing directory's logical path is not its physical path.
adr_refuse_indirect() {
  local script="$1" dir="$2" logical physical
  [[ -d "$dir" ]] || return 0
  logical="$(cd "$dir" && pwd)"
  physical="$(cd "$dir" && pwd -P)"
  if [[ "$logical" != "$physical" ]]; then
    echo "$script: refusing symlink: $dir" >&2
    return 1
  fi
  return 0
}

# Return 0 when path is absent or a regular file.
# A symlink is refused. Any other existing node is not a file.
adr_require_regular_file() {
  local script="$1" path="$2"
  if [[ -L "$path" ]]; then
    echo "$script: refusing symlink: $path" >&2
    return 1
  fi
  if [[ -e "$path" && ! -f "$path" ]]; then
    echo "$script: not a file: $path" >&2
    return 1
  fi
  return 0
}

front_genre() {
  awk '
    function yaml_unquote(s,    i, n, c, nxt, out) {
      if (substr(s, 1, 1) != "\"") return s
      sub(/^"/, "", s)
      sub(/"$/, "", s)
      n = length(s)
      out = ""
      i = 1
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\\" && i < n) {
          nxt = substr(s, i + 1, 1)
          if (nxt == "\\" || nxt == "\"") {
            out = out nxt
            i += 2
            continue
          }
        }
        out = out c
        i++
      }
      return out
    }
    NR == 1 && /^---$/ { fm = 1; next }
    fm && /^---$/ { exit }
    fm && /^genre:[[:space:]]*/ {
      line = $0
      sub(/^genre:[[:space:]]*/, "", line)
      print yaml_unquote(line)
      exit
    }
  ' "$1"
}

front_slug() {
  awk '
    function yaml_unquote(s,    i, n, c, nxt, out) {
      if (substr(s, 1, 1) != "\"") return s
      sub(/^"/, "", s)
      sub(/"$/, "", s)
      n = length(s)
      out = ""
      i = 1
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\\" && i < n) {
          nxt = substr(s, i + 1, 1)
          if (nxt == "\\" || nxt == "\"") {
            out = out nxt
            i += 2
            continue
          }
        }
        out = out c
        i++
      }
      return out
    }
    NR == 1 && /^---$/ { fm = 1; next }
    fm && /^---$/ { exit }
    fm && /^slug:[[:space:]]*/ {
      line = $0
      sub(/^slug:[[:space:]]*/, "", line)
      print yaml_unquote(line)
      exit
    }
  ' "$1"
}
