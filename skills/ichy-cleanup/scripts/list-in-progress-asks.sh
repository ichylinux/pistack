#!/usr/bin/env bash
# タスクメモの ASK を新しい順に1件1行で出す。ichy-mode の依頼なし一覧が使う。
# タスクメモは status: in-progress の ASK と、status: ready（ヒアリングを終え、実装を待つ）で
# 同じ slug の SPEC が無い ASK である。
#
#   list-in-progress-asks.sh [dir]
#
# dir の決め方は list-open-sessions.sh と同じ。ディレクトリは作らない。
# 直下の *-ASK.md だけを見る（非再帰）。in-progress は SPEC / REVIEW を持つセッションの ASK も
# 含める。ready は、同じディレクトリにファイル名の slug が同じ *-SPEC.md があれば出さない
# （REVIEW だけでは外さない）。done / abandoned などそれ以外の status は出さない。
#
# stdout はヘッダなし。1件1行、新しい順（date の降順、同じ日付なら NNN の降順、
# それも同じなら title の昇順。フェーズに分けた ASK は番号で始まる題名なので、実施順に並ぶ）:
#   <date> TAB <title> TAB <絶対パス>
# date はフロントマターの date（YYYY-MM-DD でなければファイル名の日付）。
# title はフロントマターの title（引用符を外す。空ならファイル名の slug）。タブは空白にする。
# 対象が無いとき、またはディレクトリが無いときは何も出さずに exit 0。
set -euo pipefail

if [[ $# -gt 1 || "${1:-}" == -* ]]; then
  echo "usage: list-in-progress-asks.sh [dir]" >&2
  exit 1
fi

dir="${1:-}"
while [[ "$dir" == */ && "$dir" != "/" ]]; do
  dir="${dir%/}"
done
case "$dir" in
  "" | .pistack | ./.pistack) dir="$PWD/.pistack/sessions" ;;
esac

if [[ ! -d "$dir" ]]; then
  if [[ -e "$dir" ]]; then
    echo "not a directory: $dir" >&2
    exit 1
  fi
  exit 0
fi
abs_dir="$(cd "$dir" && pwd)"

ask_name_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-ASK\.md$'
date_re='^[0-9]{4}-[0-9]{2}-[0-9]{2}$'

# fm_value <file> <key>: 先頭のフロントマターから key の値を出す（引用符を外す）。無ければ空。
fm_value() {
  awk -v key="$2" -v sq="'" '
    NR == 1 && /^---\r?$/ { infm = 1; next }
    infm && /^---\r?$/ { exit }
    infm {
      line = $0
      sub(/\r$/, "", line)
      if (tolower(substr(line, 1, length(key) + 1)) == key ":") {
        v = substr(line, length(key) + 2)
        sub(/^[ \t]+/, "", v)
        sub(/[ \t]+$/, "", v)
        q = substr(v, 1, 1)
        if (length(v) >= 2 && (q == "\"" || q == sq) && substr(v, length(v), 1) == q) v = substr(v, 2, length(v) - 2)
        print v
        exit
      }
    }
  ' "$1"
}

# has_spec <slug>: 同じディレクトリに、ファイル名の slug が一致する *-SPEC.md があれば 0。
spec_name_re='^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-SPEC\.md$'
has_spec() {
  local s base
  for s in "$abs_dir"/*-SPEC.md; do
    base="${s##*/}"
    [[ "$base" =~ $spec_name_re ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$1" ]] && return 0
  done
  return 1
}

rows=""
shopt -s nullglob
for f in "$abs_dir"/*-ASK.md; do
  [[ -f "$f" ]] || continue
  base="${f##*/}"
  [[ "$base" =~ $ask_name_re ]] || continue
  name_date="${BASH_REMATCH[1]}"
  name_slug="${BASH_REMATCH[2]}"
  seq="${BASH_REMATCH[3]}"

  status="$(fm_value "$f" status)"
  case "$status" in
    in-progress) ;;
    ready) has_spec "$name_slug" && continue ;;
    *) continue ;;
  esac

  date="$(fm_value "$f" date)"
  [[ "$date" =~ $date_re ]] || date="$name_date"

  title="$(fm_value "$f" title)"
  [[ -n "$title" ]] || title="$name_slug"
  title="${title//$'\t'/ }"

  rows+="$date"$'\t'"$seq"$'\t'"$title"$'\t'"$f"$'\n'
done
shopt -u nullglob

printf '%s' "$rows" |
  sort -t $'\t' -k1,1r -k2,2nr -k3,3 |
  awk -F'\t' -v OFS='\t' 'NF >= 4 { print $1, $3, $4 }'
