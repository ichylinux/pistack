#!/usr/bin/env bash
# Record in a REVIEW which model a fix used, and that the one regression
# re-fix of the loop was used.
#
#   fix-record.sh fix   --report <REVIEW> --model <model|->
#   fix-record.sh refix --report <REVIEW> --model <model> [--start <REVIEW>] [--replace]
#   fix-record.sh show  --latest <REVIEW> [--start <REVIEW>]
#   fix-record.sh list  --latest <REVIEW> [--start <REVIEW>] [--refix-only]
#
# Run fix or refix just before the fix child starts, so the record survives a
# crash of the child or of the caller. <model> is the value the launch really
# passes (provider/model or a slug), or the parent's model when it inherits.
# fix takes "-" when that model is unknown: the fix is recorded, its model not.
#
# --start is the REVIEW the loop began with. Records in a REVIEW below it belong
# to an earlier loop and do not make the re-fix used. Leave it out on a resume:
# every REVIEW of the slug is then looked at.
#
# fix writes "fix_model" to the front matter of --report, the REVIEW handed to
# that fix. A second call overwrites it (a restart with another model).
# refix writes "regression_refix" and drops "fix_model" from --report, so a
# REVIEW with both keys always had a normal fix after the re-fix. It exits 1 and
# writes nothing when --report has no regression finding or when a REVIEW of the
# slug (from --start on) already has the key. --replace overwrites the key in --report itself: it is only for a
# usage-limit restart of the same launch, and exits 1 when --report lacks the
# key.
#
# list prints the path of every REVIEW of the slug that has regression_refix,
# from --start (no lower bound without it) to --latest, one per line.
# --refix-only leaves out those that also have fix_model.
# show prints one line of tab-separated fields:
#   refix=<available|used>  refix_report=<path|->  fix_model=<model|->
# fix_model is the model of the last fix: the record in the REVIEW of the slug
# with the largest NNN below --latest (its fix_model, which is the later one
# when both keys are there, else regression_refix). It is - when that REVIEW has
# no record. --start does not limit it.
#
# Exit 0 on success, 1 when a file is missing or the write is refused, 2 on a
# usage error.
set -euo pipefail

HERE="${BASH_SOURCE[0]%/*}"
source "$HERE/../../ichy-cleanup/scripts/session-classify.sh"
LF="$HERE/../../ichy-fix/scripts/list-findings.sh"

usage() {
  cat >&2 <<'USAGE'
usage: fix-record.sh fix   --report <REVIEW> --model <model|->
       fix-record.sh refix --report <REVIEW> --model <model> [--start <REVIEW>] [--replace]
       fix-record.sh show  --latest <REVIEW> [--start <REVIEW>]
       fix-record.sh list  --latest <REVIEW> [--start <REVIEW>] [--refix-only]
USAGE
  exit 2
}

refuse() {
  echo "fix-record: $*" >&2
  exit 1
}

fm_value() { # <file> <key>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    !in_fm || /^---\r?$/ { exit }
    index($0, key ":") == 1 {
      v = substr($0, length(key) + 2)
      sub(/\r$/, "", v); gsub(/"/, "", v)
      sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
      print v
      exit
    }
  ' "$1"
}

set_fm_value() { # <file> <key> <value> [<key to drop>]
  local file="$1" tmp
  [[ ! -L "$file" ]] || refuse "refusing to update a symlink: $file"
  tmp="$file.ichy-tmp.$$"
  if ! awk -v key="$2" -v val="$3" -v drop="${4:-}" '
    NR == 1 && /^---\r?$/ { in_fm = 1; print; next }
    in_fm && /^---\r?$/ {
      if (!done) print key ": \"" val "\""
      in_fm = 0; closed = 1; print; next
    }
    in_fm && drop != "" && index($0, drop ":") == 1 { next }
    in_fm && index($0, key ":") == 1 { print key ": \"" val "\""; done = 1; next }
    { print }
    END { exit(closed ? 0 : 1) }
  ' "$file" >"$tmp"; then
    rm -f "$tmp"
    refuse "no front matter: $file"
  fi
  cat "$tmp" >"$file"
  rm -f "$tmp"
}

[[ $# -ge 1 ]] || usage
cmd="$1"
shift
report=""
model=""
start=""
replace=0
refix_only=0
while [[ $# -gt 0 ]]; do
  case "$cmd:$1" in
    fix:--report | refix:--report | show:--latest | list:--latest)
      [[ $# -ge 2 ]] || usage
      report="$2"
      shift 2
      ;;
    fix:--model | refix:--model)
      [[ $# -ge 2 ]] || usage
      model="$2"
      shift 2
      ;;
    refix:--start | show:--start | list:--start)
      [[ $# -ge 2 && -n "$2" ]] || usage
      start="$2"
      shift 2
      ;;
    list:--refix-only)
      refix_only=1
      shift
      ;;
    refix:--replace)
      replace=1
      shift
      ;;
    *) usage ;;
  esac
done
case "$cmd" in
  fix | refix)
    # 値はフロントマターに1行で書く。引用符・逆斜線・空白・制御文字は受け取らない
    [[ -n "$model" && "$model" != *[\"\\[:space:][:cntrl:]]* ]] || usage
    [[ "$cmd" == "fix" || "$model" != "-" ]] || usage
    ;;
  show | list) ;;
  *) usage ;;
esac
[[ -n "$report" ]] || usage
[[ -f "$report" ]] || refuse "not found: $report"
parse_session "$report" && [[ "$SESSION_KIND" == "REVIEW" ]] || usage
slug="$SESSION_SLUG"
seq=$((10#$SESSION_SEQ))
dir="$(cd "$(dirname "$report")" && pwd)"
start_seq=0
if [[ -n "$start" ]]; then
  [[ -f "$start" ]] || refuse "not found: $start"
  parse_session "$start" && [[ "$SESSION_KIND" == "REVIEW" && "$SESSION_SLUG" == "$slug" ]] || usage
  [[ "$(cd "$(dirname "$start")" && pwd)" == "$dir" ]] || usage
  start_seq=$((10#$SESSION_SEQ))
  ((start_seq <= seq)) || usage
fi

# この slug の REVIEW から、再 fix の記録と、直前の REVIEW を集める
marked=()
before=""
before_seq=-1
shopt -s nullglob
for f in "$dir"/*-REVIEW.md; do
  parse_session "$f" || continue
  [[ "$SESSION_SLUG" == "$slug" ]] || continue
  n=$((10#$SESSION_SEQ))
  ((n <= seq)) || continue
  if ((n >= start_seq)) && [[ -n "$(fm_value "$f" regression_refix)" ]] &&
    { ((!refix_only)) || [[ -z "$(fm_value "$f" fix_model)" ]]; }; then
    marked+=("$f")
  fi
  if ((n < seq && n > before_seq)); then
    before="$f"
    before_seq=$n
  fi
done
shopt -u nullglob

case "$cmd" in
  list)
    ((${#marked[@]} == 0)) || printf '%s\n' "${marked[@]}"
    ;;
  show)
    last=""
    if [[ -n "$before" ]]; then
      last="$(fm_value "$before" fix_model)"
      [[ -n "$last" ]] || last="$(fm_value "$before" regression_refix)"
    fi
    if ((${#marked[@]} > 0)); then
      printf 'refix=used\trefix_report=%s\tfix_model=%s\n' "${marked[0]}" "${last:--}"
    else
      printf 'refix=available\trefix_report=-\tfix_model=%s\n' "${last:--}"
    fi
    ;;
  fix)
    set_fm_value "$report" fix_model "$model"
    ;;
  refix)
    if ((replace)); then
      [[ -n "$(fm_value "$report" regression_refix)" ]] || refuse "no re-fix to replace in: $report"
    else
      ((${#marked[@]} == 0)) || refuse "the regression re-fix was already used: ${marked[0]}"
      rows="$(bash "$LF" "$report" --regression 2>/dev/null || true)"
      [[ -n "$rows" ]] || refuse "no regression finding in: $report"
    fi
    set_fm_value "$report" regression_refix "$model" fix_model
    ;;
esac
