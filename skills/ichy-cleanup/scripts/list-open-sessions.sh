#!/usr/bin/env bash
# 未完了のセッションを新しい順に1行で出す。ichy-mode と ichy-review がこれを使う。
#
#   list-open-sessions.sh [dir]
#
# dir が空、.pistack、.pistack/、./.pistack のときは <cwd>/.pistack/sessions。
# ディレクトリは作らない。無いときは stdout が no open session で exit 0。
# 探索は非再帰。ASK と旧形式 YYYY-MM-DD-REVIEW-<slug>-<NNN>.md は見ない。
# セッションは同じ slug の SPEC と REVIEW。git の追跡は未完了の定義に入らない。
# 解決判定と最新順は session-classify.sh（cleanup の is_review_resolved、
# NNN の数値、同一 NNN は日付、その次は SPEC が REVIEW より新しい）。
#
# 最新ファイルが superseded でない SPEC なら spec-pending。再開パスはその SPEC。
# 未解決の古い REVIEW があってもこちらが勝つ。
# それ以外で未解決の REVIEW があるなら review-open。再開パスは未解決 REVIEW の最新。
# 未解決は must-fix の open、question、または regression（fix 由来の回帰）。low と info だけの open は解決済み。
# 書き終えていない最新の REVIEW（is_review_unfinished。指摘が既に書かれていることもある）も未解決。
# それ以外（すべて superseded の SPEC のみを含む）は完了で、出さない。
#
# stdout はヘッダなし。1セッション1行、新しい順:
#   <review-open|spec-pending> <TAB> <slug> <TAB> <再開ファイルの絶対パス>
# 未完了が無ければ no open session。
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/session-classify.sh"

if [[ $# -gt 1 || "${1:-}" == -* ]]; then
  echo "usage: list-open-sessions.sh [dir]" >&2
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
  printf 'no open session\n'
  exit 0
fi

files=()
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  if is_session_file_name "$f"; then
    if [[ ! "$SESSION_SEQ" =~ ^[0-9]{1,15}$ ]]; then
      echo "list-open-sessions: sequence out of range: ${f##*/}" >&2
      exit 1
    fi
    files+=("$f")
  fi
done
shopt -u nullglob

count=${#files[@]}
if ((count == 0)); then
  printf 'no open session\n'
  exit 0
fi

slugs=()
kinds=()
statuses=()
resolved=()
i=0
while ((i < count)); do
  slugs[i]="$(slug_of "${files[i]}")"
  kinds[i]="$(kind_of "${files[i]}")"
  statuses[i]="$(report_status "${files[i]}")"
  if [[ "${kinds[i]}" == "REVIEW" ]] && is_review_resolved "${files[i]}"; then
    resolved[i]=1
  else
    resolved[i]=0
  fi
  i=$((i + 1))
done

states=()
out_slugs=()
resumes=()
newests=()
i=0
while ((i < count)); do
  seen=0
  j=0
  while ((j < i)); do
    if [[ "${slugs[j]}" == "${slugs[i]}" ]]; then
      seen=1
      break
    fi
    j=$((j + 1))
  done
  if ((seen)); then
    i=$((i + 1))
    continue
  fi

  best=$i
  j=$((i + 1))
  while ((j < count)); do
    if [[ "${slugs[j]}" == "${slugs[i]}" ]] && is_newer "${files[j]}" "${files[best]}"; then
      best=$j
    fi
    j=$((j + 1))
  done

  state=""
  resume=""
  if [[ "${kinds[best]}" == "SPEC" && "${statuses[best]}" != "superseded" ]]; then
    state="spec-pending"
    resume="${files[best]}"
  else
    u=-1
    j=0
    while ((j < count)); do
      if [[ "${slugs[j]}" == "${slugs[i]}" && "${kinds[j]}" == "REVIEW" ]] && ((resolved[j] == 0)); then
        if ((u < 0)) || is_newer "${files[j]}" "${files[u]}"; then
          u=$j
        fi
      fi
      j=$((j + 1))
    done
    if ((u >= 0)); then
      state="review-open"
      resume="${files[u]}"
    fi
  fi

  if [[ -n "$state" ]]; then
    states+=("$state")
    out_slugs+=("${slugs[i]}")
    resumes+=("$resume")
    newests+=("${files[best]}")
  fi
  i=$((i + 1))
done

n=${#states[@]}
if ((n == 0)); then
  printf 'no open session\n'
  exit 0
fi

i=0
while ((i < n)); do
  best=$i
  j=$((i + 1))
  while ((j < n)); do
    if is_newer "${newests[j]}" "${newests[best]}"; then
      best=$j
    fi
    j=$((j + 1))
  done
  if ((best != i)); then
    ts="${states[i]}"
    tslug="${out_slugs[i]}"
    tr="${resumes[i]}"
    tn="${newests[i]}"
    states[i]="${states[best]}"
    out_slugs[i]="${out_slugs[best]}"
    resumes[i]="${resumes[best]}"
    newests[i]="${newests[best]}"
    states[best]="$ts"
    out_slugs[best]="$tslug"
    resumes[best]="$tr"
    newests[best]="$tn"
  fi
  i=$((i + 1))
done

abs_of() {
  local d
  d="$(cd "$(dirname "$1")" && pwd)"
  printf '%s/%s\n' "$d" "${1##*/}"
}

i=0
while ((i < n)); do
  printf '%s\t%s\t%s\n' "${states[i]}" "${out_slugs[i]}" "$(abs_of "${resumes[i]}")"
  i=$((i + 1))
done
