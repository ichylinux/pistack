# Shared helpers for ichy-adr scripts. Sourced, not executed.
# Bash 3.2. No host-specific behavior.

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/frontmatter-lib.sh"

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

# Print the handoff items of one RETRO as "H-001<TAB><text>", one per line.
# Only the "## 次回への申し送り" section is read. A top-level list item or a
# top-level paragraph is one item; indented and wrapped lines are joined to it
# with a space. A heading with no text below it is an item too. Other headings,
# empty items, "なし", rules, and HTML comments are not items; text on the same
# line as a comment is kept. No section means no items.
# The caller deletes the RETRO when nothing is left, so whatever cannot be read
# for certain returns 1: a comment or code fence that is not closed, a comment
# opened inside a comment, and a handoff heading written in another form.
handoff_items() {
  local script="$1" file="$2"
  awk -v script="$script" '
    function emit(s) {
      gsub(/[[:space:]]+/, " ", s)
      sub(/^ /, "", s)
      sub(/ $/, "", s)
      if (s == "") return 0
      if (s !~ /^(なし|特になし|無し)(。|\.)?$/) {
        n++
        printf "H-%03d\t%s\n", n, s
      }
      return 1
    }
    function flush() {
      if (emit(text)) heading = ""
      text = ""
      open = 0
    }
    function flush_heading() {
      flush()
      emit(heading)
      heading = ""
      blank = 0
    }
    function fail(msg) {
      if (!bad) printf "%s: %s\n", script, msg > "/dev/stderr"
      bad = 1
      exit 1
    }
    # A handoff heading that is not exactly "## 次回への申し送り".
    function odd_heading(s) {
      if (s ~ /^##[[:space:]]/ && s ~ /申し送り/) return 1
      if (s ~ /^[[:space:]]*#+([[:space:]]|　)*次回への申し送り/) return 1
      return (s ~ /^[[:space:]]*[*_]*次回への申し送り[*_]*[[:space:]]*$/)
    }
    function fence_opens(s) {
      while (match(s, /^[[:space:]]*([-*+]|[0-9]+[.)])[[:space:]]+/)) s = substr(s, RLENGTH + 1)
      sub(/^[[:space:]]+/, "", s)
      if (match(s, /^```+/)) {
        if (index(substr(s, RLENGTH + 1), "`")) return 0
      } else if (!match(s, /^~~~+/)) {
        return 0
      }
      fence_char = substr(s, 1, 1)
      fence_len = RLENGTH
      return 1
    }
    function fence_closes(s) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
      if (length(s) < fence_len) return 0
      if (fence_char == "`") return (s ~ /^`+$/)
      return (s ~ /^~+$/)
    }
    # Cut a comment that starts mid-line and goes on to the next line. A comment
    # closed on the same line stays in the text, and so does "<!--" in a code span.
    function cut_open_comment(s,   done, i, e, head) {
      done = ""
      while ((i = index(s, "<!--")) > 0) {
        head = done substr(s, 1, i - 1)
        if (gsub(/`/, "`", head) % 2 == 1) {
          done = head "<!--"
          s = substr(s, i + 4)
          continue
        }
        e = index(substr(s, i + 2), "-->")
        if (!e) {
          comment = 1
          return head
        }
        done = head substr(s, i, e + 4)
        s = substr(s, i + e + 4)
      }
      return done s
    }
    { sub(/\r$/, "") }
    insec && fence {
      text = text " " $0
      if (fence_closes($0)) fence = 0
      next
    }
    !comment && /^## / {
      if (insec) flush_heading()
      insec = ($0 ~ /^## 次回への申し送り[[:space:]]*$/)
      if (!insec && odd_heading($0)) fail("unexpected handoff heading: " $0)
      next
    }
    !insec {
      if (odd_heading($0)) fail("unexpected handoff heading: " $0)
      next
    }
    {
      line = $0
      rest = 0
      if (comment) {
        end = index(line, "-->")
        if (index(end ? substr(line, 1, end - 1) : line, "<!--"))
          fail("comment opened inside a comment in the handoff section")
        if (!end) next
        comment = 0
        line = substr(line, end + 3)
        sub(/^[[:space:]]+/, "", line)
        if (line != "") blank = 1
        rest = 1
      }
      while (match(line, /^[[:space:]]*<!--/)) {
        indent = substr(line, 1, RLENGTH - 4)
        line = substr(line, RLENGTH - 3)
        end = index(substr(line, 3), "-->")
        if (!end) {
          comment = 1
          next
        }
        line = substr(line, end + 5)
        sub(/^[[:space:]]+/, "", line)
        line = indent line
        rest = 1
      }
      if (line ~ /^[[:space:]]*$/) {
        if (!rest) blank = 1
        next
      }
      if (!rest && line ~ /^#+[[:space:]]/) {
        flush_heading()
        sub(/^#+[[:space:]]+/, "", line)
        heading = cut_open_comment(line)
        next
      }
      if (!rest && line ~ /^---+[[:space:]]*$/) {
        flush()
        blank = 0
        next
      }
      fence = fence_opens(line)
      if (!fence) line = cut_open_comment(line)
      bullet = (line ~ /^([-*+]|[0-9]+[.)])([[:space:]]|$)/)
      indented = (line ~ /^[[:space:]]/)
      if (bullet || !open || (blank && !indented)) {
        flush()
        sub(/^[[:space:]]+/, "", line)
        sub(/^([-*+]|[0-9]+[.)])([[:space:]]+|$)/, "", line)
        open = 1
      }
      text = text " " line
      blank = 0
    }
    END {
      if (bad) exit 1
      if (comment) fail("unterminated comment in the handoff section")
      if (fence) fail("unterminated code fence in the handoff section")
      if (insec) flush_heading()
    }
  ' "$file"
}

# The line that a task memo carries for one handoff item. It names the RETRO
# without a path, because the RETRO is deleted. The text is part of the line, so
# a RETRO recreated under the same name does not match an old memo by number.
handoff_source_line() {
  local base="${1##*/}"
  printf -- '- 申し送り元: %s %s %s\n' "${base%-RETRO.md}" "$2" "$3"
}

# Print the first ASK file in <dir> that carries <line>. Returns 1 when none does.
handoff_find_memo() {
  local line="$1" dir="$2" f
  [[ -d "$dir" && ! -L "$dir" ]] || return 1
  for f in "$dir"/*-ASK.md; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    if LC_ALL=C grep -qxF -- "$line" "$f"; then
      printf '%s\n' "$f"
      return 0
    fi
  done
  return 1
}
