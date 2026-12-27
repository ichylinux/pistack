#!/usr/bin/env bash
# List findings in an ichy-review report.
#
#   list-findings.sh [report.md|dir] [--open|--all|--must-fix|--regression|--question] [--strict] [--include-closed]
#   list-findings.sh <report.md> --summary
#   list-findings.sh <report.md> --sync-frontmatter
#
# --must-fix lists open findings whose severity is not low or info.
# --regression lists findings whose state is regression (any severity). A
# regression is a stop marker, not an open finding: --open, --must-fix, and
# the counts never include it.
# --question lists findings whose state is question (any severity). A question
# is not open either: --open and --must-fix never include it.
# --summary prints one line computed from the finding blocks:
#   critical=<n> high=<n> medium=<n> open=<n> question=<n> regression=<n> status=<s>
# (tab-separated). Severity counts are every block by its heading. open is the
# open rows of any severity. status is the value the rules give: ok when there
# are no findings; partial when a regression exists; fixed when nothing is
# open or question; open when nothing is fixed, wontfix, or question; partial
# otherwise. --sync-frontmatter writes the severity counts and that status into
# the front matter (a superseded status is kept) and prints the same line. It
# never changes the written line: only finish-review.sh marks a review finished. It
# needs a report file with a status line in its front matter, or exits 1.
# An empty stdout means those severities are the only open rows, or none are open.
#
# Directory: newest *-REVIEW.md by mtime among non-superseded reports
# (tie: basename lexicographic). Use --include-closed to include superseded.
# No argument, or .pistack, .pistack/, or ./.pistack, means <cwd>/.pistack/sessions.
# The directory is not created. Only that directory is scanned (no recursion).
# Exit 3 when the report contains no ### R-### finding blocks.
set -euo pipefail

target=""
if [[ $# -ge 1 && "$1" != --* ]]; then
  if [[ -z "${1// /}" ]]; then
    echo "usage: $(basename "$0") [report.md|dir] [--open|--all|--must-fix|--regression|--question] [--strict] [--include-closed]" >&2
    exit 1
  fi
  target="${1%/}"
  shift
fi
mode="--open"
strict=0
include_closed=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --open | --all | --must-fix | --regression | --question | --summary | --sync-frontmatter) mode="$1" ;;
    --strict) strict=1 ;;
    --include-closed) include_closed=1 ;;
    *)
      echo "unknown option: $1" >&2
      exit 1
      ;;
  esac
  shift
done

# <dir> 直下の *-REVIEW.md を files に足す（非再帰）
# ただし YYYY-MM-DD-<slug>-<NNN>-REVIEW.md の形を満たすものだけを対象にする。
is_report_name() {
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-REVIEW\.md$ ]]
}

collect_reports() {
  local d="$1" f
  shopt -s nullglob
  for f in "$d"/*-REVIEW.md; do
    if is_report_name "$f"; then
      files+=("$f")
    else
      printf 'list-findings: ignoring %s (not YYYY-MM-DD-<slug>-<NNN>-REVIEW.md)\n' "${f##*/}" >&2
    fi
  done
  shopt -u nullglob
}

# 旧形式のレポート名か（YYYY-MM-DD-REVIEW-<slug>-<NNN>.md）
is_legacy_name() {
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-REVIEW-(.+)-[0-9]+\.md$ ]]
}

# 旧形式（YYYY-MM-DD-REVIEW-<slug>-<NNN>.md）の件数
legacy_count() {
  local d="$1" f n=0
  shopt -s nullglob
  for f in "$d"/*.md; do
    if is_legacy_name "$f"; then
      n=$((n + 1))
    fi
  done
  shopt -u nullglob
  printf '%s\n' "$n"
}

warn_legacy() {
  local d="$1" n
  [[ -d "$d" ]] || return 0
  n="$(legacy_count "$d")"
  ((n > 0)) || return 0
  printf 'list-findings: %s legacy report(s) ignored in %s\n' "$n" "$d" >&2
}

case "$target" in
  "" | .pistack | ./.pistack) target="$PWD/.pistack/sessions" ;;
esac

files=()

report_fm_status() {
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

pick_newer() {
  local candidate="$1" current="$2"
  if [[ "$candidate" -nt "$current" ]]; then
    echo "$candidate"
    return
  fi
  if [[ "$candidate" -ot "$current" ]]; then
    echo "$current"
    return
  fi
  local base="${candidate##*/}" cbase="${current##*/}"
  if [[ "$base" > "$cbase" ]]; then
    echo "$candidate"
  else
    echo "$current"
  fi
}

if [[ -n "$target" ]]; then
  if [[ -d "$target" ]]; then
    files=()
    warn_legacy "$target"
    collect_reports "$target"
    if ((${#files[@]} == 0)); then
      echo "no *-REVIEW.md in $target" >&2
      exit 1
    fi
  elif [[ ! -f "$target" ]]; then
    echo "not found: $target" >&2
    exit 1
  fi
fi

orig_target_is_file=0
if [[ -f "$target" ]]; then
  orig_target_is_file=1
  : # 単一レポート指定: そのまま解析する
else
  candidates=()
  for f in "${files[@]}"; do
    st="$(report_fm_status "$f")"
    if [[ -n "$st" ]]; then
      case "$st" in
        open | ok | partial | fixed | superseded) ;;
        *)
          echo "list-findings: warning: unknown report status in ${f##*/}: ${st}" >&2
          ;;
      esac
    fi
    if [[ "$include_closed" -eq 0 && "$st" == "superseded" ]]; then
      continue
    fi
    candidates+=("$f")
  done
  if ((${#candidates[@]} == 0)); then
    echo "no eligible *-REVIEW.md in $target (all superseded? use --include-closed)" >&2
    exit 1
  fi
  newest="${candidates[0]}"
  for f in "${candidates[@]}"; do
    [[ "$f" == "$newest" ]] && continue
    newest="$(pick_newer "$f" "$newest")"
  done
  target="$newest"
fi

[[ -f "$target" ]] || {
  echo "not found: $target" >&2
  exit 1
}

summary_line() { # <report>
  awk '
    BEGIN { region = "normal"; id = "" }
    function norm(s) {
      sub(/\r$/, "", s)
      gsub(/[*`_]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return tolower(s)
    }
    function flush() {
      if (id == "") return
      total++
      sev_count[tolower(sev)]++
      if (state == "regression") regression++
      else if (state == "question") question++
      else if (state == "fixed" || state == "wontfix") closed++
      else open++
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
        state = ""
        next
      }
      if ($0 ~ /^## /) { flush(); next }
      if ($0 ~ /^[ \t]*- 状態:/) {
        state = $0; sub(/^[ \t]*- 状態:[ \t]*/, "", state)
        state = norm(state)
        next
      }
    }
    END {
      flush()
      if (total == 0) st = "ok"
      else if (regression > 0) st = "partial"
      else if (open + question == 0) st = "fixed"
      else if (closed + question == 0) st = "open"
      else st = "partial"
      printf "critical=%d\thigh=%d\tmedium=%d\topen=%d\tquestion=%d\tregression=%d\tstatus=%s\n", \
        sev_count["critical"], sev_count["high"], sev_count["medium"], open, question, regression, st
      extra = ""
      if (sev_count["low"] > 0) extra = extra ", low: " sev_count["low"]
      if (sev_count["info"] > 0) extra = extra ", info: " sev_count["info"]
      printf "severity: { critical: %d, high: %d, medium: %d%s }\n", \
        sev_count["critical"], sev_count["high"], sev_count["medium"], extra > "/dev/stderr"
    }
  ' "$1"
}

if [[ "$mode" == "--summary" || "$mode" == "--sync-frontmatter" ]]; then
  if [[ "$mode" == "--sync-frontmatter" && "$orig_target_is_file" -ne 1 ]]; then
    echo "list-findings: --sync-frontmatter needs a report file" >&2
    exit 1
  fi
  sev_err="$(mktemp)"
  line="$(summary_line "$target" 2>"$sev_err")"
  sev_line="$(cat "$sev_err")"
  rm -f "$sev_err"
  if [[ "$mode" == "--sync-frontmatter" ]]; then
    want="${line##*status=}"
    if [[ -L "$target" ]]; then
      echo "list-findings: refusing to update a symlink: $target" >&2
      exit 1
    fi
    if ! awk '
      NR == 1 && /^---\r?$/ { in_fm = 1; next }
      in_fm && /^---\r?$/ { exit }
      in_fm && /^status:/ { found = 1; exit }
      END { exit(found ? 0 : 1) }
    ' "$target"; then
      echo "list-findings: no status line in the front matter: $target" >&2
      exit 1
    fi
    tmp_out="$target.ichy-tmp.$$"
    awk -v want="$want" -v sev="$sev_line" '
      NR == 1 && /^---\r?$/ { in_fm = 1; print; next }
      in_fm && /^---\r?$/ {
        if (!saw_sev) print sev
        in_fm = 0; print; next
      }
      in_fm && /^severity:/ { print sev; saw_sev = 1; next }
      in_fm && /^status:/ {
        cur = $0; sub(/\r$/, "", cur); sub(/^status:[ \t]*/, "", cur); gsub(/"/, "", cur)
        if (tolower(cur) == "superseded") print; else print "status: " want
        next
      }
      { print }
    ' "$target" >"$tmp_out"
    cat "$tmp_out" >"$target"
    rm -f "$tmp_out"
  fi
  printf '%s\n' "$line"
  exit 0
fi

awk -v mode="$mode" -v strict="$strict" '
# region: normal | comment | fence — 見出し・項目は normal のみ評価
BEGIN { finding_count = 0; region = "normal" }
function normalize_state(s) {
  sub(/\r$/, "", s)
  gsub(/[*`_]/, "", s)
  sub(/^[ \t]+/, "", s)
  sub(/[ \t]+$/, "", s)
  return tolower(s)
}
function state_is_known(s) {
  return s == "open" || s == "fixed" || s == "wontfix" || s == "question" || s == "regression"
}
function state_is_openish() {
  if (state_empty || state == "" || state == "open") return 1
  if (has_state_line && !state_empty && !state_is_known(state)) return 1
  return 0
}
function sev_is_must_fix(s, t) {
  t = tolower(s)
  gsub(/^[ \t]+/, "", t)
  gsub(/[ \t]+$/, "", t)
  return t != "low" && t != "info"
}
function strict_warns() {
  if (!strict) return 0
  if (mode == "--all") return 1
  if (mode == "--regression") return state == "regression"
  if (mode == "--question") return state == "question"
  if (!state_is_openish()) return 0
  if (mode == "--must-fix" && !sev_is_must_fix(sev)) return 0
  return 1
}
function emit_row() {
  if (mode == "--all") return 1
  if (mode == "--regression") return state == "regression"
  if (mode == "--question") return state == "question"
  if (!state_is_openish()) return 0
  if (mode == "--must-fix" && !sev_is_must_fix(sev)) return 0
  return 1
}
function flush() {
  if (id == "") return
  if (has_state_line && !state_empty && !state_is_known(state)) {
    printf "list-findings: warning: %s unknown 状態: %s\n", id, state > "/dev/stderr"
  }
  if (strict_warns()) {
    if (!has_place) printf "list-findings: warning: %s missing 場所\n", id > "/dev/stderr"
    else if (place_empty) printf "list-findings: warning: %s empty 場所\n", id > "/dev/stderr"
    if (!has_problem) printf "list-findings: warning: %s missing 問題\n", id > "/dev/stderr"
    else if (problem_empty) printf "list-findings: warning: %s empty 問題\n", id > "/dev/stderr"
    if (!has_state_line) printf "list-findings: warning: %s missing 状態\n", id > "/dev/stderr"
    else if (state_empty) printf "list-findings: warning: %s empty 状態\n", id > "/dev/stderr"
  }
  if (emit_row()) {
    printf "%s\t%s\t%s\t%s\n", id, sev, (state == "" ? "open" : state), title
  }
  id = ""
}
{
  sub(/\r$/, "")
  if (region == "comment") {
    if ($0 ~ /-->/) region = "normal"
    next
  }
  if (region == "fence") {
    if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = "normal"
    next
  }
  if ($0 ~ /<!--/) {
    region = "comment"
    if ($0 ~ /-->/) region = "normal"
    next
  }
  if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) {
    region = "fence"
    next
  }
  if ($0 ~ /^### R-[0-9]+ \[/) {
    flush()
    finding_count++
    id = $0; sub(/^### /, "", id); sub(/[ \t].*/, "", id)
    sev = $0; sub(/^### [^[]*\[/, "", sev); sub(/\].*/, "", sev)
    title = $0; sub(/^### [^ ]+ \[[^]]*\][ \t]*/, "", title)
    state = ""
    has_place = 0
    has_problem = 0
    has_state_line = 0
    place_empty = 0
    problem_empty = 0
    state_empty = 0
    next
  }
  if ($0 ~ /^## /) {
    flush()
    next
  }
  if ($0 ~ /^[ \t]*- 場所:/) {
    has_place = 1
    v = $0; sub(/^[ \t]*- 場所:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
    if (v == "") place_empty = 1
    next
  }
  if ($0 ~ /^[ \t]*- 問題:/) {
    has_problem = 1
    v = $0; sub(/^[ \t]*- 問題:[ \t]*/, "", v); sub(/[ \t]+$/, "", v)
    if (v == "") problem_empty = 1
    next
  }
  if ($0 ~ /^[ \t]*- 状態:/) {
    has_state_line = 1
    state = $0; sub(/^[ \t]*- 状態:[ \t]*/, "", state); sub(/[ \t]+$/, "", state)
    state = normalize_state(state)
    if (state == "") state_empty = 1
    next
  }
}
END {
  if (region == "comment") {
    print "list-findings: warning: unclosed HTML comment at end of report" > "/dev/stderr"
  } else if (region == "fence") {
    print "list-findings: warning: unclosed code fence at end of report" > "/dev/stderr"
  }
  flush()
  if (finding_count == 0) {
    print "no findings in report" > "/dev/stderr"
    exit 3
  }
}
' "$target"