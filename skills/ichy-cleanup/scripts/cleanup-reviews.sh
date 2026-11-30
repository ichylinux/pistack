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
# ASK（*-ASK.md）は知識の記録なので、探索も削除もしない。
# 見つけたら stderr に移行ヒントを出す。
# セッション = 同じ slug の SPEC / REVIEW の集合。削除条件は「REVIEW が1件以上あり、
# その REVIEW がすべて解決済み」。解決済みならセッションの SPEC / REVIEW をすべて削除する（ASK は残す）。
# SPEC のみ（REVIEW なし）のセッションは、--keep-latest 指定時を除いて削除しない
# （未レビューの仕様を消さない）。ただし同一セッションの SPEC がすべて superseded
# （置換済み）なら、REVIEW が無くても削除対象にする（残すと次の cleanup でも
# spec only として永久に残るため）。
# セッションの最新ファイルが superseded でない SPEC なら、その SPEC はまだレビューされて
# いないので、セッションごと残す（newer SPEC pending review）。ただし --keep-latest 指定時は
# 最新1件（= その SPEC）だけを残す通常動作にする。
# 解決済み = status が ok / fixed で未対応指摘が0件、指摘が0件、または superseded。
# SPEC の status と指摘は解決判定に使わない（SPEC は指摘レポートではない）。
# 最新判定は NNN の数値順を第一キーにし、同一 NNN では日付 → SPEC 優先
# （NNN は 3 桁ゼロ詰めだが 1000 以上は 4 桁。日付は共有連番より優先しない）。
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
  --keep-latest         keep the newest file of each session (SPEC or REVIEW,
                        even when the session has no REVIEW)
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
# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md を1か所で解析し、
# SESSION_DATE / SESSION_SLUG / SESSION_SEQ / SESSION_KIND に格納する。
session_name_re='^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(REVIEW|SPEC)\.md$'
SESSION_DATE=""
SESSION_SLUG=""
SESSION_SEQ=""
SESSION_KIND=""
parse_session() {
  local base="${1##*/}"
  if [[ "$base" =~ $session_name_re ]]; then
    SESSION_DATE="${BASH_REMATCH[1]}"
    SESSION_SLUG="${BASH_REMATCH[2]}"
    SESSION_SEQ="${BASH_REMATCH[3]}"
    SESSION_KIND="${BASH_REMATCH[4]}"
    return 0
  fi
  return 1
}

is_session_file_name() {
  parse_session "$1"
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
# slug は貪欲に取り、末尾の数字を NNN とする（slug 内の数字列に騙されない）
slug_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_SLUG"
}

# YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md -> REVIEW / SPEC
kind_of() {
  parse_session "$1" || return 1
  printf '%s\n' "$SESSION_KIND"
}

# <a> が <b> より新しいか（mtime に依存しない。セッション内の一貫した全順序）
# 1) NNN の数値順（共有連番なのでセッション内の論理順はこれで決まる）
# 2) 同一 NNN なら日付（文字列）
# 3) 同一日付なら SPEC を REVIEW より新しく扱う（新しい SPEC を消さない安全側）
# 4) それも同じならファイル名（同値でも最新を1件に定めるため）
# 日付が逆転していても NNN が大きいファイルを新しいとみなす（R-001）。
is_newer() {
  local da db sa sb ka kb
  parse_session "$1" || return 1
  da="$SESSION_DATE"
  sa="$SESSION_SEQ"
  ka="$SESSION_KIND"
  parse_session "$2" || return 1
  db="$SESSION_DATE"
  sb="$SESSION_SEQ"
  kb="$SESSION_KIND"
  if ((10#$sa != 10#$sb)); then
    ((10#$sa > 10#$sb))
    return
  fi
  if [[ "$da" != "$db" ]]; then
    [[ "$da" > "$db" ]]
    return
  fi
  if [[ "$ka" != "$kb" ]]; then
    [[ "$ka" == "SPEC" ]]
    return
  fi
  [[ "${1##*/}" > "${2##*/}" ]]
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
      sub(/\r$/, "", s)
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
      sub(/\r$/, "")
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
    END {
      flush()
      bad = (region == "normal" ? 0 : 1)
      printf "%d %d %d\n", total, open, bad
    }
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
  read -r total open unclosed <<<"$(findings_summary "$f")"
  [[ "${unclosed:-0}" == "0" ]] || return 1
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
statuses=()
resolved=()
newest=()
i=0
while ((i < count)); do
  slugs[i]="$(slug_of "${files[i]}")"
  kinds[i]="$(kind_of "${files[i]}")"
  if [[ ! "$SESSION_SEQ" =~ ^[0-9]{1,15}$ ]]; then
    echo "cleanup-reviews: sequence out of range: ${files[i]##*/}" >&2
    exit 1
  fi
  statuses[i]="$(report_status "${files[i]}")"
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
    # 同一セッション（同一 slug）では NNN → 日付 → SPEC の数値順の最大が最新
    # （NNN は 3 桁ゼロ詰めだが 1000 以上は 4 桁なので文字列比較では逆転する）
    if [[ "${slugs[j]}" == "${slugs[i]}" ]] && is_newer "${files[j]}" "${files[best]}"; then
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
  st="${statuses[i]}"
  total=""
  open=""
  unclosed=0
  if [[ "$kind" == "REVIEW" ]]; then
    read -r total open unclosed <<<"$(findings_summary "$f")"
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

  # セッションの最新ファイルが superseded でない SPEC = 未レビューの新しい SPEC
  newest_i="${newest[i]}"
  pending_spec=""
  if [[ "${kinds[newest_i]}" == "SPEC" ]] && [[ "${statuses[newest_i]}" != "superseded" ]]; then
    pending_spec="${files[newest_i]}"
  fi

  # REVIEW が無いセッションでも、SPEC がすべて superseded なら置換済みとして削除可能
  all_spec_superseded=0
  if ((has_review == 0)); then
    all_spec_superseded=1
    j=0
    while ((j < count)); do
      if [[ "${slugs[j]}" == "${slugs[i]}" ]] && [[ "${kinds[j]}" == "SPEC" ]] &&
        [[ "${statuses[j]}" != "superseded" ]]; then
        all_spec_superseded=0
        break
      fi
      j=$((j + 1))
    done
  fi

  if [[ "$kind" == "REVIEW" && "${unclosed:-0}" != "0" ]]; then
    reason="unclosed comment or code fence"
  elif [[ "$blocker" == "$f" ]]; then
    case "$st" in
      "") reason="no status in frontmatter" ;;
      ok | fixed | open | partial) reason="unresolved (status=$st, open $open/$total)" ;;
      *) reason="unknown status: $st" ;;
    esac
  elif [[ -n "$blocker" ]]; then
    reason="session unresolved (see ${blocker##*/})"
  elif ((has_review == 0)) && ((all_spec_superseded == 0)) && ((keep_latest == 0)); then
    # --keep-latest は SPEC のみのセッションにも効く（最新1件だけ残す）
    reason="spec only; no REVIEW in session"
  elif [[ -n "$pending_spec" ]] && ((keep_latest == 0)); then
    # 解決済み REVIEW より後に作られた未レビューの SPEC は消さない（セッションごと残す）
    if [[ "$pending_spec" == "$f" ]]; then
      reason="newer SPEC pending review"
    else
      reason="session has newer SPEC pending review (see ${pending_spec##*/})"
    fi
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
