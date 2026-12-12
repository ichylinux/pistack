# Shared by pick-resume-session.sh and session-scope.sh: which uncommitted
# paths belong to a session. Sourced, not run.
#
# load_porcelain <sessions dir> fills PORC with the paths of
# `git status --porcelain=v1 -z -uall` (both sides of a rename or copy),
# relative to the repository top TOP. PISTACK_REL is the sessions directory
# relative to TOP. Outside a work tree PORC stays empty.
# session_file_hit <path> <slug>: the path is a SPEC, REVIEW, or ASK file of
# that slug in the sessions directory.
# file_cite_list <file>: the paths a SPEC or REVIEW cites (`- 場所:` lines,
# tokens of an item whose label starts with 変更ファイル or 触ったファイル and
# of unlabeled lines in an 実装メモ section, and tokens of an item whose label
# starts with 触ったファイル in a 対応ログ section), as <exact|prefix> TAB <path>.
# file_cites <file>: one of those cites hits a path in PORC.

session_file_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(REVIEW|SPEC|ASK)\.md$'
place_re='^[[:space:]]*-[[:space:]]場所:[[:space:]]*([^[:space:]]+)[[:space:]]*$'
suffix_re='^(.+):([0-9]+):([0-9]+)$'
line_re='^(.+):([0-9]+)$'
list_item_re='^([[:space:]]*)-[[:space:]]*(.*)$'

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

# text_cite_list <text>: 1行のうちパスらしいトークンを、末尾が / なら prefix、それ以外は exact で出す。
# 区切りは空白、半角と全角の読点とカンマ、句点、括弧、鉤括弧、バッククォート、コロン（URL を除く）。
text_cite_list() {
  local chunk="$1" sep tok part cite
  for sep in ',' '`' '、' '。' '，' '（' '）' '「' '」' '：'; do
    chunk="${chunk//"$sep"/ }"
  done
  set -f
  for tok in $chunk; do
    if [[ "$tok" == *"://"* ]]; then
      continue
    fi
    for part in ${tok//:/ }; do
      if [[ "$part" != */* && "$part" != *.* ]]; then
        continue
      fi
      if [[ "$part" == -* || "$part" == "." || "$part" == ".." ]]; then
        continue
      fi
      cite="$(normalize_cite "$part")"
      if [[ "$cite" == */ ]]; then
        printf 'prefix\t%s\n' "$cite"
      else
        printf 'exact\t%s\n' "$cite"
      fi
    done
  done
  set +f
}

# list_label <line>: その行がラベルのあるリスト項目（`- <ラベル>:`）なら 0。
# ラベルは `- ` の後ろから最初の `:` / `：` までで、空でなく、バッククォートと `/` と `.` を含まない。
# 空白や注記は含んでよい。行頭がコマンドやパスの行はラベルにならない。
# LABEL_INDENT（`-` の前の字下げの幅）、LABEL、LABEL_REST（区切りの後ろ）を書く。
list_label() {
  local body head alt
  [[ "$1" =~ $list_item_re ]] || return 1
  LABEL_INDENT=${#BASH_REMATCH[1]}
  body="${BASH_REMATCH[2]}"
  head="${body%%:*}"
  alt="${body%%：*}"
  if ((${#alt} < ${#head})); then
    head="$alt"
    LABEL_REST="${body#*：}"
  else
    LABEL_REST="${body#*:}"
  fi
  [[ "$head" != "$body" && "$head" == *[![:space:]]* ]] || return 1
  [[ "$head" != *[\`/.]* ]] || return 1
  LABEL="$head"
}

# file_cite_list <file>: そのファイルが引用するパスを1行1件で出す。
# `- 場所:` の引用は exact。次の項目（ラベルの後ろと、その下の続きの行）は text_cite_list で読む。
# 項目は、空でなく字下げが項目の行以下の行で終わる。空行では終わらない。
# 実装メモの節では、ラベルが `変更ファイル` か `触ったファイル` で始まる項目と、ラベルの無い行。
# ほかのラベルの項目（`- 検証コマンドと結果（注記）:`、`- 残課題:`、`- 003 R-001:` など）は読まない。
# 対応ログの節では、ラベルが `触ったファイル` で始まる項目だけ。説明文の中の語では読まない。
#   <exact|prefix> TAB <リポジトリルートからの相対パス>
file_cite_list() {
  local file="$1" line in_memo in_log item item_indent indent
  in_memo=0
  in_log=0
  # item: 0 は項目の外、1 は読む項目の中、2 は読まない項目の中
  item=0
  item_indent=0
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    if [[ "$line" == "## "* ]]; then
      in_memo=0
      in_log=0
      item=0
      if [[ "$line" == *"実装メモ"* ]]; then
        in_memo=1
      elif [[ "$line" == *"対応ログ"* ]]; then
        in_log=1
      fi
      continue
    elif [[ "$line" == "#"* && "$line" == *"実装メモ"* ]]; then
      in_memo=1
      item=0
      continue
    fi
    if [[ "$line" =~ $place_re ]]; then
      printf 'exact\t%s\n' "$(normalize_cite "${BASH_REMATCH[1]}")"
    fi
    indent="${line%%[![:space:]]*}"
    if [[ "$item" -ne 0 && "$line" == *[![:space:]]* ]] && ((${#indent} <= item_indent)); then
      item=0
    fi
    if [[ "$item" -eq 1 ]]; then
      text_cite_list "$line"
    elif [[ "$item" -eq 2 ]]; then
      continue
    elif [[ "$in_log" -eq 1 ]]; then
      if list_label "$line" && [[ "$LABEL" == 触ったファイル* ]]; then
        item=1
        item_indent=$LABEL_INDENT
        text_cite_list "$LABEL_REST"
      fi
    elif [[ "$in_memo" -eq 1 ]]; then
      if ! list_label "$line"; then
        text_cite_list "$line"
      elif [[ "$LABEL" == 変更ファイル* || "$LABEL" == 触ったファイル* ]]; then
        item=1
        item_indent=$LABEL_INDENT
        text_cite_list "$LABEL_REST"
      else
        item=2
        item_indent=$LABEL_INDENT
      fi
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

