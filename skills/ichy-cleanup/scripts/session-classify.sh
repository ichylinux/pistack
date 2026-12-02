#!/usr/bin/env bash
session_name_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(REVIEW|SPEC)\.md$'
SESSION_DATE=""
SESSION_SLUG=""
SESSION_SEQ=""
SESSION_KIND=""
parse_session() {
  local base="${1##*/}"
  if [[ "$base" =~ $session_name_re ]]; then
    SESSION_DATE="${BASH_REMATCH[1]}"
    SESSION_SLUG="${BASH_REMATCH[2]}"
    SESSION_SEQ="${BASH_REMATCH[3]}"
    SESSION_KIND="${BASH_REMATCH[4]}"
    return 0
  fi
  return 1
}

is_session_file_name() {
  parse_session "$1"
}
slug_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_SLUG"
}

kind_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_KIND"
}

is_newer() {
  local da db sa sb ka kb
  parse_session "$1" || return 1
  da="$SESSION_DATE"
  sa="$SESSION_SEQ"
  ka="$SESSION_KIND"
  parse_session "$2" || return 1
  db="$SESSION_DATE"
  sb="$SESSION_SEQ"
  kb="$SESSION_KIND"
  if ((10#$sa != 10#$sb)); then
    ((10#$sa > 10#$sb))
    return
  fi
  if [[ "$da" != "$db" ]]; then
    [[ "$da" > "$db" ]]
    return
  fi
  if [[ "$ka" != "$kb" ]]; then
    [[ "$ka" == "SPEC" ]]
    return
  fi
  [[ "${1##*/}" > "${2##*/}" ]]
}
report_status() {
  awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    in_fm && /^---\r?$/ { exit }
    in_fm && /^[Ss][Tt][Aa][Tt][Uu][Ss]:/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[Ss][Tt][Aa][Tt][Uu][Ss]:[ \t]*/, "", line)
      gsub(/"/, "", line)
      sub(/[ \t]+$/, "", line)
      print tolower(line)
      exit
    }
  ' "$1"
}

findings_summary() {
  awk '
    BEGIN { region = "normal"; total = 0; open = 0; id = "" }
    function norm(s) {
      sub(/\r$/, "", s)
      gsub(/[*`_]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return tolower(s)
    }
    function known(s) { return s == "open" || s == "fixed" || s == "wontfix" || s == "question" }
    function flush() {
      if (id == "") return
      total++
      if (state == "" || !has_line || state == "open" || (has_line && !known(state))) open++
      id = ""
    }
    {
      sub(/\r$/, "")
      if (region == "comment") { if ($0 ~ /-->/) region = "normal"; next }
      if (region == "fence") { if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = "normal"; next }
      if ($0 ~ /<!--/) { region = "comment"; if ($0 ~ /-->/) region = "normal"; next }
      if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) { region = "fence"; next }
      if ($0 ~ /^### R-[0-9]+ \[/) {
        flush()
        id = $0; sub(/^### /, "", id); sub(/[ \t].*/, "", id)
        state = ""; has_line = 0
        next
      }
      if ($0 ~ /^## /) { flush(); next }
      if ($0 ~ /^[ \t]*- 状態:/) {
        has_line = 1
        state = $0; sub(/^[ \t]*- 状態:[ \t]*/, "", state); sub(/[ \t]+$/, "", state)
        state = norm(state)
        next
      }
    }
    END {
      flush()
      bad = (region == "normal" ? 0 : 1)
      printf "%d %d %d\n", total, open, bad
    }
  ' "$1"
}
is_review_resolved() {
  local f="$1" st total open
  st="$(report_status "$f")"
  read -r total open unclosed <<<"$(findings_summary "$f")"
  [[ "${unclosed:-0}" == "0" ]] || return 1
  case "$st" in
    ok | fixed) ;;
    superseded) return 0 ;;
    open | partial)
      ((total == 0)) && return 0
      return 1
      ;;
    *) return 1 ;;
  esac
  ((total == 0)) && return 0
  ((open == 0)) && return 0
  return 1
}
