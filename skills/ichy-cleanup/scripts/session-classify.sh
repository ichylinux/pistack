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
  # total open unclosed blocking
  # blocking は must-fix の未対応（重要度が low / info 以外の open・空・不明）と、
  # 重要度に関係ない question と regression。low / info の open は open には数えるが blocking には数えない。
  # regression は fix 由来の回帰の印で、open には数えない（打ち切り専用）。解決済みは妨げる。
  awk '
    BEGIN { region = "normal"; total = 0; open = 0; blocking = 0; id = "" }
    function norm(s) {
      sub(/\r$/, "", s)
      gsub(/[*`_]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return tolower(s)
    }
    function known(s) { return s == "open" || s == "fixed" || s == "wontfix" || s == "question" }
    function blocks(s, t) {
      t = tolower(s)
      gsub(/^[ \t]+/, "", t)
      gsub(/[ \t]+$/, "", t)
      return t != "low" && t != "info"
    }
    function flush() {
      if (id == "") return
      total++
      if (state == "question" || state == "regression") blocking++
      else if (state == "" || !has_line || state == "open" || (has_line && !known(state))) {
        open++
        if (blocks(sev)) blocking++
      }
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
        sev = $0; sub(/^### [^[]*\[/, "", sev); sub(/\].*/, "", sev)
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
      printf "%d %d %d %d\n", total, open, bad, blocking
    }
  ' "$1"
}
is_review_resolved() {
  local f="$1" st total open unclosed blocking
  st="$(report_status "$f")"
  read -r total open unclosed blocking <<<"$(findings_summary "$f")"
  [[ "${unclosed:-0}" == "0" ]] || return 1
  case "$st" in
    superseded) return 0 ;;
    ok | fixed | open | partial)
      (( ${blocking:-0} == 0 )) && return 0
      return 1
      ;;
    *) return 1 ;;
  esac
}
