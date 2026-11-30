#!/usr/bin/env bash
# Delete resolved ichy-review reports.
#
#   cleanup-reviews.sh [dir|report.md] [--apply] [--keep-superseded]
#                      [--keep-latest] [--allow-tracked]
#
# dir 省略時は tmp/pistack/（無ければ $CLEANUP_REVIEWS_TMP_DIR 配下の pistack/）。
# 既定はドライランで、--apply のときだけ削除する。
# 探索は非再帰で、旧 tmp/ 直下は見ない（明示パスを渡したときを除く）。
# 探索 glob は *-REVIEW.md だが、YYYY-MM-DD-<slug>-<NNN>-REVIEW.md の形を満たすものだけを対象にする。
# 旧形式（*-REVIEW-*.md）は対象外。見つけたら stderr に移行ヒントを出す。
# 削除対象は、セッション（同じタイトル）のレポートがすべて解決済みのものだけ。
# 解決済み = status が ok / fixed で未対応指摘が0件、指摘が0件、または superseded。
# セッションに未解決が1件でも残れば、そのセッションの 001 以降はすべて残す。
# superseded はセッションが解決済みなら既定で削除（--keep-superseded で残す）。
# git 管理下は --allow-tracked のときだけ対象になる。
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
usage: cleanup-reviews.sh [dir|report.md] [--apply] [--keep-superseded] [--keep-latest] [--allow-tracked]
  (no dir)              tmp/pistack if it exists, else $CLEANUP_REVIEWS_TMP_DIR/pistack
  --apply               actually delete (default: dry run)
  --keep-superseded     keep superseded reports (default: delete them)
  --keep-latest         keep the newest report of each title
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
#   - ファイル: そのファイルのみ
if [[ -z "$target" || "$target" == "tmp" ]]; then
  target="tmp/pistack"
  if [[ ! -d "$target" ]]; then
    target="${CLEANUP_REVIEWS_TMP_DIR:-/tmp}/pistack"
  fi
fi

# 新形式のレポート名か（探索対象を名前で検証する）
is_report_name() {
  local base="${1##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-REVIEW\.md$ ]]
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

if [[ -d "$target" ]]; then
  dir="$target"
  files=()
  shopt -s nullglob
  for f in "$dir"/*-REVIEW.md; do
    if is_report_name "$f"; then
      files+=("$f")
    else
      printf 'cleanup-reviews: ignoring %s (not YYYY-MM-DD-<slug>-<NNN>-REVIEW.md)\n' "${f##*/}" >&2
    fi
  done
  shopt -u nullglob
  warn_legacy "$dir"
elif [[ -f "$target" ]]; then
  dir="$(dirname "$target")"
  is_report_name "$target" || {
    echo "not a report name: $target" >&2
    exit 1
  }
  files=("$target")
else
  echo "not found: ${target:-tmp}" >&2
  exit 1
fi

if ((${#files[@]} == 0)); then
  echo "no *-REVIEW.md in $dir"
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

# YYYY-MM-DD-<slug>-<NNN>-REVIEW.md -> <slug>
slug_of() {
  local base="${1##*/}"
  # slug は貪欲に取り、末尾の数字を NNN とする（slug 内の数字列に騙されない）
  if [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-REVIEW\.md$ ]]; then
    printf '%s\n' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

# git 管理下のファイルは既定で削除しない（誤コミットしたレポート対策）
is_tracked() {
  command -v git >/dev/null 2>&1 || return 1
  local d
  d="$(dirname "$1")"
  git -C "$d" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 1
  git -C "$d" ls-files --error-unmatch -- "$(basename "$1")" >/dev/null 2>&1
}

# レポート単体が「対応済み」か（status と指摘の状態だけを見る。git 追跡などの安全弁は見ない）
is_resolved() {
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

# --- 前計算: セッション（slug）・レポート単体の解決済みフラグ・同セッションの最新レポート ---
count=${#files[@]}
slug=()
resolved=()
newest=()
i=0
while ((i < count)); do
  slug[i]="$(slug_of "${files[i]}")"
  if is_resolved "${files[i]}"; then resolved[i]=1; else resolved[i]=0; fi
  i=$((i + 1))
done

i=0
while ((i < count)); do
  best=$i
  j=0
  while ((j < count)); do
    # 同一日付・同一 slug ではファイル名の辞書順最大が最新（NNN は 3 桁前提、mtime に依存しない）
    if [[ "${slug[j]}" == "${slug[i]}" ]] && [[ "${files[j]##*/}" > "${files[best]##*/}" ]]; then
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
  st="$(report_status "$f")"
  read -r total open <<<"$(findings_summary "$f")"
  reason=""

  # セッション（同じタイトル）に未解決のレポートが1件でもあれば、001 からのすべてを残す
  blocker=""
  j=0
  while ((j < count)); do
    if ((resolved[j] == 0)) && [[ "${slug[j]}" == "${slug[i]}" ]]; then
      blocker="${files[j]}"
      break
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
  elif [[ "$st" == "superseded" ]] && ((keep_superseded)); then
    reason="superseded; kept by --keep-superseded"
  elif ((keep_latest)) && ((newest[i] == i)); then
    reason="newest report for this title (--keep-latest)"
  elif ((allow_tracked == 0)) && is_tracked "$f"; then
    reason="tracked by git; pass --allow-tracked to delete"
  fi

  if [[ -z "$reason" ]]; then
    deletable+=("$f")
    printf 'DELETE [%-10s] open %s/%-3s %s\n' "$st" "$open" "$total" "$f"
  else
    printf 'KEEP   [%-10s] open %s/%-3s %s  <- %s\n' "${st:-unknown}" "$open" "$total" "$f" "$reason"
  fi
  i=$((i + 1))
done

if ((${#deletable[@]} == 0)); then
  echo "nothing to delete (${#files[@]} report(s) checked)"
  exit 0
fi

if ((apply == 0)); then
  echo "dry run: ${#deletable[@]} report(s) would be deleted; re-run with --apply"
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
echo "deleted $deleted report(s); $((${#files[@]} - deleted)) left in $dir"
