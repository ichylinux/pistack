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

session_file_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(REVIEW|SPEC|ASK)\.md$'
place_re='^[[:space:]]*-[[:space:]]場所:[[:space:]]*([^[:space:]]+)[[:space:]]*$'
suffix_re='^(.+):([0-9]+):([0-9]+)$'
line_re='^(.+):([0-9]+)$'

PORC=()
TOP=""
PISTACK_REL=""

load_porcelain() {
  local dir="$1" top sess_phys entry xy path expect_new
  PORC=()
  TOP=""
  PISTACK_REL=""
  if [[ ! -d "$dir" ]]; then
    return 0
  fi
  if ! sess_phys="$(cd "$dir" 2>/dev/null && pwd -P)"; then
    return 0
  fi
  if ! top="$(git -C "$sess_phys" rev-parse --show-toplevel 2>/dev/null)"; then
    return 0
  fi
  if ! TOP="$(cd "$top" 2>/dev/null && pwd -P)"; then
    TOP=""
    return 0
  fi
  if [[ "$sess_phys" == "$TOP" ]]; then
    PISTACK_REL="."
  elif [[ "$sess_phys" == "$TOP"/* ]]; then
    PISTACK_REL="${sess_phys#"$TOP"/}"
  else
    TOP=""
    return 0
  fi
  expect_new=0
  while IFS= read -r -d '' entry || [[ -n "${entry:-}" ]]; do
    if [[ "$expect_new" -eq 1 ]]; then
      PORC+=("$entry")
      expect_new=0
      continue
    fi
    # XY、空白、パス。R と C は次のフィールドもパスで、新しい側と古い側の両方を数える。
    if [[ "${#entry}" -lt 4 ]]; then
      continue
    fi
    xy="${entry:0:2}"
    path="${entry:3}"
    PORC+=("$path")
    case "$xy" in
      *R*|*C*) expect_new=1 ;;
    esac
  done < <(git -C "$TOP" status --porcelain=v1 -z -uall 2>/dev/null || true)
}

session_file_hit() {
  local rel="$1" slug="$2" base dirpart
  case "$rel" in
    */*)
      base="${rel##*/}"
      dirpart="${rel%/*}"
      ;;
    *)
      base="$rel"
      dirpart="."
      ;;
  esac
  [[ "$dirpart" == "$PISTACK_REL" ]] || return 1
  [[ "$base" =~ $session_file_re ]] || return 1
  [[ "${BASH_REMATCH[2]}" == "$slug" ]]
}

porcelain_has() {
  local want="$1" mode="$2" i p n
  n=${#PORC[@]}
  i=0
  while ((i < n)); do
    p="${PORC[i]}"
    if [[ "$mode" == prefix ]]; then
      if [[ "${p#"$want"}" != "$p" ]]; then
        return 0
      fi
    elif [[ "$p" == "$want" ]]; then
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

normalize_cite() {
  local s="$1"
  if [[ "$s" =~ $suffix_re ]]; then
    s="${BASH_REMATCH[1]}"
  elif [[ "$s" =~ $line_re ]]; then
    s="${BASH_REMATCH[1]}"
  fi
  if [[ -n "$TOP" && "$s" == "$TOP"/* ]]; then
    s="${s#"$TOP"/}"
  fi
  printf '%s\n' "$s"
}

memo_line_hits() {
  local line="$1" chunk tok cite hit
  chunk="${line//,/ }"
  hit=1
  set -f
  for tok in $chunk; do
    if [[ "$tok" != */* && "$tok" != *.* ]]; then
      continue
    fi
    if [[ "$tok" == *"://"* || "$tok" == -* || "$tok" == "." || "$tok" == ".." ]]; then
      continue
    fi
    cite="$(normalize_cite "$tok")"
    if [[ "$cite" == */ ]]; then
      if porcelain_has "$cite" prefix; then
        hit=0
        break
      fi
    elif porcelain_has "$cite" exact; then
      hit=0
      break
    fi
  done
  set +f
  return "$hit"
}

file_cites() {
  local file="$1" line in_memo cite
  in_memo=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "$line" == "## "* ]]; then
      if [[ "$line" == *"実装メモ"* ]]; then
        in_memo=1
      else
        in_memo=0
      fi
    elif [[ "$line" == "#"* && "$line" == *"実装メモ"* ]]; then
      in_memo=1
    fi
    if [[ "$line" =~ $place_re ]]; then
      cite="$(normalize_cite "${BASH_REMATCH[1]}")"
      if porcelain_has "$cite" exact; then
        return 0
      fi
    fi
    if [[ "$in_memo" -eq 1 ]] && memo_line_hits "$line"; then
      return 0
    fi
  done <"$file"
  return 1
}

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

# session-scope.sh は判定の関数だけを使う。
if [[ "${BASH_SOURCE[0]}" != "$0" ]]; then
  return 0
fi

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
