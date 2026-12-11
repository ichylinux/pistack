# Shared by pick-resume-session.sh and session-scope.sh: which uncommitted
# paths belong to a session. Sourced, not run.
#
# load_porcelain <sessions dir> fills PORC with the paths of
# `git status --porcelain=v1 -z -uall` (both sides of a rename or copy),
# relative to the repository top TOP. PISTACK_REL is the sessions directory
# relative to TOP. Outside a work tree PORC stays empty.
# session_file_hit <path> <slug>: the path is a SPEC, REVIEW, or ASK file of
# that slug in the sessions directory.
# file_cite_list <file>: the paths a SPEC or REVIEW cites (`- 場所:` lines and
# tokens in an 実装メモ section), as <exact|prefix> TAB <path>.
# file_cites <file>: one of those cites hits a path in PORC.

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

# file_cite_list <file>: そのファイルが引用するパスを1行1件で出す。
# `- 場所:` の引用は exact、実装メモの節の行のトークンは末尾が / なら prefix、それ以外は exact。
#   <exact|prefix> TAB <リポジトリルートからの相対パス>
file_cite_list() {
  local file="$1" line in_memo cite chunk tok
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
      printf 'exact\t%s\n' "$cite"
    fi
    if [[ "$in_memo" -eq 1 ]]; then
      chunk="${line//,/ }"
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
          printf 'prefix\t%s\n' "$cite"
        else
          printf 'exact\t%s\n' "$cite"
        fi
      done
      set +f
    fi
  done <"$file"
}

# cite_hits <mode> <cite> <path>: 引用 1件がパス 1件に当たるか
cite_hits() {
  if [[ "$1" == prefix ]]; then
    [[ "${3#"$2"}" != "$3" ]]
  else
    [[ "$3" == "$2" ]]
  fi
}

# file_cites <file>: そのファイルの引用が、未コミットのパスのどれかに当たるか
# 一覧は先に全部受け取る。途中で return すると、まだ書いている file_cite_list が
# 閉じたパイプへ書いて EPIPE になり、stderr に write error が出るため。
file_cites() {
  local file="$1" mode cite list
  list="$(file_cite_list "$file")"
  while IFS=$'\t' read -r mode cite; do
    [[ -n "$cite" ]] || continue
    if porcelain_has "$cite" "$mode"; then
      return 0
    fi
  done <<<"$list"
  return 1
}

