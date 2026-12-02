#!/usr/bin/env bash
# SPEC / REVIEW のファイル名、最新順、REVIEW の解決判定。
# cleanup-reviews.sh と list-open-sessions.sh が同じ規則を使う。
# 解決判定は status と指摘だけを見る。git の追跡は見ない。
# 最新は NNN の数値、同一 NNN は日付、その次は SPEC が REVIEW より新しい。
# このファイルは source する。単体では削除も列挙もしない。
# 新形式のセッションファイル名か（探索対象を名前で検証する）
# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md を1か所で解析し、
# SESSION_DATE / SESSION_SLUG / SESSION_SEQ / SESSION_KIND に格納する。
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
# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md -> <slug>
# slug は貪欲に取り、末尾の数字を NNN とする（slug 内の数字列に騙されない）
slug_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_SLUG"
}

# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md -> REVIEW / SPEC
kind_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_KIND"
}

# <a> が <b> より新しいか（mtime に依存しない。セッション内の一貫した全順序）
# 1) NNN の数値順（共有連番なのでセッション内の論理順はこれで決まる）
# 2) 同一 NNN なら日付（文字列）
# 3) 同一日付なら SPEC を REVIEW より新しく扱う（新しい SPEC を消さない安全側）
# 4) それも同じならファイル名（同値でも最新を1件に定めるため）
# 日付が逆転していても NNN が大きいファイルを新しいとみなす（R-001）。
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
# frontmatter の status（ichy-review / list-findings.sh と同じ解釈）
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

# "総指摘数 未対応数" を返す（HTML コメントとコードフェンス内は無視）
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
# REVIEW 単体が「対応済み」か（status と指摘の状態だけを見る。git 追跡などの安全弁は見ない）
is_review_resolved() {
  local f="$1" st total open
  st="$(report_status "$f")"
  read -r total open unclosed <<<"$(findings_summary "$f")"
  [[ "${unclosed:-0}" == "0" ]] || return 1
  case "$st" in
    ok | fixed) ;;
    superseded) return 0 ;; # 新レポートに置換済み = このセッションは終わっている
    open | partial)
      # 指摘0件なら対応不要で終わった（未記入テンプレート含む）
      ((total == 0)) && return 0
      return 1
      ;;
    *) return 1 ;;
  esac
  ((total == 0)) && return 0
  ((open == 0)) && return 0
  return 1
}
