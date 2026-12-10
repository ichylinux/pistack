#!/usr/bin/env bash
# 未完了セッションの再開先を決める。ichy-mode と ichy-review がこれを使う。
#
#   pick-resume-session.sh [dir]
#
# dir は同じディレクトリの list-open-sessions.sh にそのまま渡す。
# ディレクトリは作らない。
#
# 未完了が無いときは no open session。
# 1件のときは git を見ず、resume、状態、slug、再開ファイルの絶対パス。
# 2件以上で、未コミットの差分がちょうど1セッションなら、その行を resume で出す。
# 差分が無いとき、または2セッション以上にあるときは choose のあと、
# list-open-sessions.sh と同じ順で、各行の末尾に dirty か clean を付ける。
# git が失敗したとき、または対象が作業ツリーの外のときは、どのセッションも clean。
# 他の実行が保持するセッションは候補から外す。このスクリプトは claim を取得しない。
# 候補が無く、未完了が1件以上あったときは busy と、
# busy、状態、slug、パス、host:owner の行を出す。
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/claim.sh"

LIST="${BASH_SOURCE[0]%/*}/list-open-sessions.sh"

source "${BASH_SOURCE[0]%/*}/session-scope-lib.sh"

row_is_dirty() {
  local idx="$1" slug resume i n
  slug="${slugs[$idx]}"
  resume="${paths[$idx]}"
  n=${#PORC[@]}
  if ((n == 0)); then
    return 1
  fi
  i=0
  while ((i < n)); do
    if session_file_hit "${PORC[i]}" "$slug"; then
      return 0
    fi
    i=$((i + 1))
  done
  if [[ -f "$resume" ]] && file_cites "$resume"; then
    return 0
  fi
  return 1
}

if ! out="$("$LIST" "$@")"; then
  exit 1
fi

if [[ "$out" == "no open session" ]]; then
  printf 'no open session\n'
  exit 0
fi

states=()
slugs=()
paths=()
while IFS= read -r line || [[ -n "$line" ]]; do
  [[ -n "$line" ]] || continue
  IFS=$'\t' read -r st sl pa <<<"$line"
  states+=("$st")
  slugs+=("$sl")
  paths+=("$pa")
done <<<"$out"

n=${#states[@]}
if ((n == 0)); then
  printf 'no open session\n'
  exit 0
fi

sess_dir="$(dirname "${paths[0]}")"
k_states=()
k_slugs=()
k_paths=()
b_states=()
b_slugs=()
b_paths=()
b_who=()
i=0
while ((i < n)); do
  claim_classify "$(claim_file_for_sessions "$sess_dir" "${slugs[i]}")"
  if [[ "$CLAIM_STATE" == "held" ]]; then
    b_states+=("${states[i]}")
    b_slugs+=("${slugs[i]}")
    b_paths+=("${paths[i]}")
    b_who+=("${CLAIM_HOST}:${CLAIM_OWNER}")
  else
    k_states+=("${states[i]}")
    k_slugs+=("${slugs[i]}")
    k_paths+=("${paths[i]}")
  fi
  i=$((i + 1))
done

kn=${#k_states[@]}
if ((kn == 0)); then
  printf 'busy\n'
  i=0
  bn=${#b_states[@]}
  while ((i < bn)); do
    printf 'busy\t%s\t%s\t%s\t%s\n' "${b_states[i]}" "${b_slugs[i]}" "${b_paths[i]}" "${b_who[i]}"
    i=$((i + 1))
  done
  exit 0
fi

states=()
slugs=()
paths=()
i=0
while ((i < kn)); do
  states[i]="${k_states[i]}"
  slugs[i]="${k_slugs[i]}"
  paths[i]="${k_paths[i]}"
  i=$((i + 1))
done
n=$kn

if ((n == 1)); then
  printf 'resume\t%s\t%s\t%s\n' "${states[0]}" "${slugs[0]}" "${paths[0]}"
  exit 0
fi

load_porcelain "$(dirname "${paths[0]}")"

marks=()
dirty_n=0
dirty_at=0
i=0
while ((i < n)); do
  if row_is_dirty "$i"; then
    marks+=("dirty")
    dirty_n=$((dirty_n + 1))
    dirty_at=$i
  else
    marks+=("clean")
  fi
  i=$((i + 1))
done

if ((dirty_n == 1)); then
  printf 'resume\t%s\t%s\t%s\n' "${states[$dirty_at]}" "${slugs[$dirty_at]}" "${paths[$dirty_at]}"
  exit 0
fi

printf 'choose\n'
i=0
while ((i < n)); do
  printf '%s\t%s\t%s\t%s\n' "${states[$i]}" "${slugs[$i]}" "${paths[$i]}" "${marks[$i]}"
  i=$((i + 1))
done
