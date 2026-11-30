#!/usr/bin/env bash
# Delete resolved ichy-review / ichy-execute sessions.
#
#   cleanup-reviews.sh [dir|report.md|spec.md] [--apply] [--keep-superseded]
#                      [--keep-latest] [--allow-tracked]
#
# dir 省略時は tmp/pistack/（無ければ $CLEANUP_REVIEWS_TMP_DIR 配下の pistack/）。
# 既定はドライランで、--apply のときだけ削除する。
# 探索は非再帰で、旧 tmp/ 直下は見ない（明示パスを渡したときを除く）。
# 探索 glob は *-REVIEW.md と *-SPEC.md だが、YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md
# の形を満たすものだけを対象にする。旧形式（*-REVIEW-*.md）は対象外。
# 見つけたら stderr に移行ヒントを出す。
# セッション = 同じ slug の SPEC / REVIEW の集合。削除条件は「REVIEW が1件以上あり、
# その REVIEW がすべて解決済み」。解決済みなら SPEC を含むセッション全ファイルを削除する。
# SPEC のみ（REVIEW なし）のセッションは削除しない（未レビューの仕様を消さない）。
# 解決済み = status が ok / fixed で未対応指摘が0件、指摘が0件、または superseded。
# SPEC の status と指摘は解決判定に使わない（SPEC は指摘レポートではない）。
# セッションに未解決の REVIEW が1件でも残れば、そのセッションの 001 以降はすべて残す。
# superseded はセッションが解決済みなら既定で削除（--keep-superseded で SPEC / REVIEW とも残す）。
# git 管理下は --allow-tracked のときだけ対象になる（SPEC も同じ）。
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
usage: cleanup-reviews.sh [dir|report.md|spec.md] [--apply] [--keep-superseded]
                          [--keep-latest] [--allow-tracked]
  (no dir)              tmp/pistack if it exists, else $CLEANUP_REVIEWS_TMP_DIR/pistack
  --apply               actually delete (default: dry run)
  --keep-superseded     keep superseded SPEC/REVIEW files (default: delete them)
  --keep-latest         keep the newest file of each session (SPEC or REVIEW)
  --allow-tracked       allow deleting files tracked by git
EOF
}

target=""
apply=0
keep_superseded=0
keep_latest=0
allow_tracked=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply) apply=1 ;;
    --keep-superseded) keep_superseded=1 ;;
    --keep-latest) keep_latest=1 ;;
    --allow-tracked) allow_tracked=1 ;;
    -h | --help) usage; exit 0 ;;
    --*)
      echo "unknown option: $1" >&2
      usage
      exit 1
      ;;
    *)
      if [[ -n "$target" ]]; then
        echo "unexpected argument: $1" >&2
        exit 1
      fi
      target="$1"
      ;;
  esac
  shift
done

[[ "$target" == "./tmp" ]] && target="tmp"

# 探索対象の決定
#   - 引数なし / tmp / ./tmp: tmp/pistack。無ければ fallback/pistack
#   - ディレクトリ: その直下のみ
#   - ファイル: 同じディレクトリ・同じ slug のセッション全体（SPEC / REVIEW のどちらでも）
if [[ -z "$target" || "$target" == "tmp" ]]; then
  target="tmp/pistack"
  if [[ ! -d "$target" ]]; then
    target="${CLEANUP_REVIEWS_TMP_DIR:-/tmp}/pistack"
  fi
fi

# 新形式のセッションファイル名か（探索対象を名前で検証する）
is_session_file_name() {
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]]
}

# 旧形式のレポート名か（YYYY-MM-DD-REVIEW-<slug>-<NNN>.md）
is_legacy_name() {
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-REVIEW-(.+)-[0-9]+\.md$ ]]
}

# 対象ディレクトリ内の旧形式レポート数（新形式と旧形式以外の *-REVIEW-* は数えない）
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
  printf 'cleanup-reviews: %s legacy report(s) ignored in %s (rename to YYYY-MM-DD-<slug>-<NNN>-REVIEW.md)\n' "$n" "$d" >&2
}

# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md -> <slug>
slug_of() {
  local base="${1##*/}"
  # slug は貪欲に取り、末尾の数字を NNN とする（slug 内の数字列に騙されない）
  if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md -> REVIEW / SPEC
kind_of() {
  local base="${1##*/}"
  if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]]; then
    printf '%s\n' "${BASH_REMATCH[2]}"
    return 0
  fi
  return 1
}

dir_mode=0
explicit_slug=""
if [[ -d "$target" ]]; then
  dir="$target"
  dir_mode=1
elif [[ -f "$target" ]]; then
  dir="$(dirname "$target")"
  is_session_file_name "$target" || {
    echo "not a report name: $target (expected YYYY-MM-DD-<slug>-<NNN>-REVIEW.md or -SPEC.md)" >&2
    exit 1
  }
  explicit_slug="$(slug_of "$target")"
else
  echo "not found: ${target:-tmp}" >&2
  exit 1
fi

files=()
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  if is_session_file_name "$f"; then
    if ((dir_mode == 1)) || [[ "$(slug_of "$f")" == "$explicit_slug" ]]; then
      files+=("$f")
    fi
  elif ((dir_mode == 1)); then
    printf 'cleanup-reviews: ignoring %s (not YYYY-MM-DD-<slug>-<NNN>-REVIEW.md or -SPEC.md)\n' "${f##*/}" >&2
  fi
done
shopt -u nullglob
if ((dir_mode == 1)); then
  warn_legacy "$dir"
fi

if ((${#files[@]} == 0)); then
  echo "no *-SPEC.md / *-REVIEW.md in $dir"
  exit 0
fi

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
    END { flush(); printf "%d %d\n", total, open }
  ' "$1"
}

# git 管理下のファイルは既定で削除しない（誤コミットしたレポート対策）
is_tracked() {
  command -v git >/dev/null 2>&1 || return 1
  local d
  d="$(dirname "$1")"
  git -C "$d" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  git -C "$d" ls-files --error-unmatch -- "$(basename "$1")" >/dev/null 2>&1
}

# REVIEW 単体が「対応済み」か（status と指摘の状態だけを見る。git 追跡などの安全弁は見ない）
is_review_resolved() {
  local f="$1" st total open
  st="$(report_status "$f")"
  read -r total open <<<"$(findings_summary "$f")"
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

# --- 前計算: セッション（slug）・種別・REVIEW 単体の解決済みフラグ・同セッションの最新ファイル ---
count=${#files[@]}
slugs=()
kinds=()
resolved=()
newest=()
i=0
while ((i < count)); do
  slugs[i]="$(slug_of "${files[i]}")"
  kinds[i]="$(kind_of "${files[i]}")"
  if [[ "${kinds[i]}" == "REVIEW" ]] && is_review_resolved "${files[i]}"; then
    resolved[i]=1
  else
    resolved[i]=0
  fi
  i=$((i + 1))
done

i=0
while ((i < count)); do
  best=$i
  j=0
  while ((j < count)); do
    # 同一セッション（同一 slug）ではファイル名の辞書順最大が最新
    # （NNN は 3 桁前提、mtime に依存しない。SPEC / REVIEW を問わない）
    if [[ "${slugs[j]}" == "${slugs[i]}" ]] && [[ "${files[j]##*/}" > "${files[best]##*/}" ]]; then
      best=$j
    fi
    j=$((j + 1))
  done
  newest[i]=$best
  i=$((i + 1))
done

deletable=()
printf '# dir: %s (%s)\n' "$dir" "$([[ $apply -eq 1 ]] && echo apply || echo dry-run)"

i=0
while ((i < count)); do
  f="${files[i]}"
  kind="${kinds[i]}"
  st="$(report_status "$f")"
  total=""
  open=""
  if [[ "$kind" == "REVIEW" ]]; then
    read -r total open <<<"$(findings_summary "$f")"
  fi
  reason=""

  # セッション内の未解決 REVIEW を探す（SPEC は解決判定に使わない）。
  # 未解決が1件でもあれば、そのセッションの SPEC / REVIEW をすべて残す。
  blocker=""
  has_review=0
  j=0
  while ((j < count)); do
    if [[ "${slugs[j]}" == "${slugs[i]}" ]] && [[ "${kinds[j]}" == "REVIEW" ]]; then
      has_review=1
      if ((resolved[j] == 0)); then
        blocker="${files[j]}"
        break
      fi
    fi
    j=$((j + 1))
  done

  if [[ "$blocker" == "$f" ]]; then
    case "$st" in
      "") reason="no status in frontmatter" ;;
      ok | fixed | open | partial) reason="unresolved (status=$st, open $open/$total)" ;;
      *) reason="unknown status: $st" ;;
    esac
  elif [[ -n "$blocker" ]]; then
    reason="session unresolved (see ${blocker##*/})"
  elif ((has_review == 0)); then
    reason="spec only; no REVIEW in session"
  elif [[ "$st" == "superseded" ]] && ((keep_superseded)); then
    reason="superseded; kept by --keep-superseded"
  elif ((keep_latest)) && ((newest[i] == i)); then
    reason="newest file for this session (--keep-latest)"
  elif ((allow_tracked == 0)) && is_tracked "$f"; then
    reason="tracked by git; pass --allow-tracked to delete"
  fi

  if [[ -z "$reason" ]]; then
    deletable+=("$f")
    if [[ "$kind" == "REVIEW" ]]; then
      printf 'DELETE [%s][%-10s] open %s/%-3s %s\n' "$kind" "$st" "$open" "$total" "$f"
    else
      printf 'DELETE [%s][%-10s] %s\n' "$kind" "$st" "$f"
    fi
  else
    if [[ "$kind" == "REVIEW" ]]; then
      printf 'KEEP   [%s][%-10s] open %s/%-3s %s  <- %s\n' "$kind" "${st:-unknown}" "$open" "$total" "$f" "$reason"
    else
      printf 'KEEP   [%s][%-10s] %s  <- %s\n' "$kind" "${st:-unknown}" "$f" "$reason"
    fi
  fi
  i=$((i + 1))
done

if ((${#deletable[@]} == 0)); then
  echo "nothing to delete (${#files[@]} file(s) checked)"
  exit 0
fi

if ((apply == 0)); then
  echo "dry run: ${#deletable[@]} file(s) would be deleted; re-run with --apply"
  exit 0
fi

deleted=0
for f in "${deletable[@]}"; do
  if rm -f -- "$f"; then
    deleted=$((deleted + 1))
  else
    echo "failed to delete: $f" >&2
  fi
done
echo "deleted $deleted file(s); $((${#files[@]} - deleted)) left in $dir"
