#!/usr/bin/env bash
# Delete resolved ichy-review / ichy-execute sessions.
#
#   cleanup-reviews.sh [dir|report.md|spec.md] [--apply] [--keep-superseded]
#                      [--keep-latest] [--slug <slug>]... [--porcelain]
#
# --porcelain prints each file as one tab-separated line instead:
#   <DELETE|KEEP|SKIP> TAB <slug> TAB <kind> TAB <absolute path> TAB <reason>
# (kind is SPEC, REVIEW, ASK, or ARENA; reason is empty for DELETE; a SKIP
# reason is host:owner). The summary lines go to stderr.
#
# dir 省略時、および .pistack / .pistack/ / ./.pistack は <cwd>/.pistack/sessions。
# ディレクトリは作らない。
# 既定はドライランで、--apply のときだけ削除する。
# 探索は非再帰。
# 探索 glob は *-REVIEW.md と *-SPEC.md だが、YYYY-MM-DD-<slug>-<NNN>-(REVIEW|SPEC).md
# の形を満たすものだけを対象にする。旧形式（*-REVIEW-*.md）は対象外。
# ASK（YYYY-MM-DD-<slug>-<NNN>-ASK.md）は、削除対象セッションと同じ slug のときだけ
# `DELETE [ASK]` / `KEEP [ASK]` として一緒に扱う。ASK の内容は RETRO に移っている前提で、
# --keep-latest / --keep-superseded では ASK を残さない（履歴のフラグは SPEC / REVIEW 用）。
# 解決済みでないセッションの ASK は残す。
# SPEC / REVIEW のあるセッションでも、同じ slug の ASK が1件でも done でなければ、
# そのセッションの SPEC / REVIEW / ASK / ARENA をすべて残す（ASK not done）。
# --keep-latest / --keep-superseded でも、そのセッションのファイルは消さない。
# REVIEW がすべて解決済みでも、最新の SPEC（superseded を除く）が ready か implementing なら、
# まだ実装が終わっていないので、そのセッションの SPEC / REVIEW / ASK / ARENA をすべて残す
# （SPEC not implemented）。解決判定とは別に残す条件で、ASK not done より前に見る。
# --slug <slug>（繰り返し可）は、ディレクトリ実行の対象をその slug だけに絞る。
# 指定外の slug のファイルは出力にも出さない。明示パスとは併用できない。
# SPEC / REVIEW が1件も無い slug（ASK だけ）も、すべての ASK が done ならセッションとして
# 扱う。開始日は最古の ASK ファイル名日付になる。done でない ASK が1件でもあれば残す
# （次の「取りやめた ASK」だけが例外）。
# ready（ヒアリングを終え、実装を待つ ASK）も done ではない。ready の ASK だけの slug は残す。
# 取りやめた ASK（status: abandoned）: ASK だけの slug で、すべての ASK が done か abandoned、
# abandoned が1件以上あるときは、RETRO が無くても削除する（決定を実装していないため）。
# --slug も明示パスも無いディレクトリ実行だけで行う。セッション完了や振り返りの自動の cleanup は
# --slug か明示パスを使うので、取りやめた ASK を消さない。次のどれかなら slug ごと残す。
#   - フェーズの ASK（## 前提 に「- フェーズ:」の行）が1件でもある。ichy-mode が
#     前のフェーズの完了をファイルの有無で判断し、abandoned の ASK を開き直して使うため。
#   - git の HEAD に無い、または HEAD から未コミットの変更がある ASK が1件でもある
#     （消すと内容を戻せない）。リポジトリ外と無視ファイルも同じ。
#   --apply では、rm の直前に slug 単位で同じ条件と claim をもう一度確かめる。判定の後に
#   変わった slug は丸ごと残し、先に出した DELETE の行の後に KEEP（または SKIP）の行を出す。
# セッション = 同じ slug の SPEC / REVIEW / ASK の集合。SPEC / REVIEW が無いときは、
# すべての ASK が done なら ASK だけで 1 セッションになる。
# 削除条件は「REVIEW が1件以上あり、その REVIEW がすべて解決済み」。
# 削除条件を満たすセッションは SPEC / REVIEW / ASK をすべて削除する。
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
# git 管理下かどうかは削除条件にしない（SPEC / ASK も同じ。取りやめた ASK だけは上の条件で見る）。削除は rm。
# --apply で削除に成功した追跡ファイルだけを、その後 1 コミットにまとめる。
# メッセージは 1 行の chore(cleanup): 完了した ichy セッションを削除。
# パスは git commit -- <pathspec> だけ。一括 add と commit -a は使わない。
# ドライランの git は、取りやめた ASK の判定の読み取りだけで、HEAD も index も動かさない。toplevel が取れないときはコミットせず、エラーにもしない。
# コミット失敗時は削除を戻さず、stderr に cleanup-reviews: commit failed: を出して exit 1。
# 明示パスに ASK を渡すと従来どおり `not a report name` で exit 1。
# 上記を満たして削除してよいセッションでも、隣の retrospecives/ に
# フロントマターの slug が一致し、session_date または sessions の各値の日付が
# 一致する *-RETRO.md が無いときは残す。
# session_date は、その slug の SPEC / REVIEW のファイル名日付の最古である。
# 同じタイトルの RETRO は1本で、sessions に記録したセッションの開始日を持つ。
# 前のセッションを削除した後の後続セッション（最古日付が新しい）は、
# その開始日が sessions にあれば同じ RETRO で削除できる。
# SPEC / REVIEW が無い ASK だけのセッションでは、最古の ASK ファイル名日付を使う。
# ASK の日付は、SPEC / REVIEW があるセッションの session_date を動かさない。
# slug は日付で分割しない。session_id は見ない（sessions の値の日付だけを見る）。
# RETRO ファイル自体は削除しない。このゲートを外すフラグは無い。
# slug の RETRO はあるが、記録した開始日 d が S < d <= E（E は SPEC / REVIEW の最大日付、
# ASK だけなら ASK の最大日付）にあるときは、`no RETRO` ではなく
# `RETRO date mismatch (retro=<d> session=<S>); run fix-retro-start-date.sh` で残す。
# slug ごとに `fix: ...` の行を要約行の前に出す（porcelain では stderr）。cleanup は RETRO を書き換えない。
# 他の実行が保持するセッションは削除しない。ドライランと --apply の両方で
# SKIP [busy] <path>  <- <host>/<harness>:<owner>（ハーネスが分からなければ <host>:<owner>）を出す。.pistack/claims は消さない。
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/session-classify.sh"
source "${BASH_SOURCE[0]%/*}/claim.sh"

porcelain_row() { # <DELETE|KEEP|SKIP> <slug> <kind> <path> <reason>
  printf '%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5"
}

# kind_tag <path>: ASK または ARENA（ファイル名の種別。表示用）
kind_tag() {
  local k="${1##*-}"
  printf '%s' "${k%.md}"
}
skip_if_held() { # <slug> <path> — held なら SKIP を出して 0
  local slug="$1" f="$2"
  claim_classify "$(claim_file_for_sessions "$dir" "$slug")"
  if [[ "$CLAIM_STATE" == "held" ]]; then
    if ((porcelain)); then
      porcelain_row SKIP "$slug" "$(kind_tag "$f")" "$f" "$CLAIM_HOST:$CLAIM_OWNER"
      return 0
    fi
    printf 'SKIP [busy] %s  <- %s\n' "$f" "$(claim_holder)"
    return 0
  fi
  return 1
}


usage() {
  cat >&2 <<'EOF'
usage: cleanup-reviews.sh [dir|report.md|spec.md] [--apply] [--keep-superseded]
                          [--keep-latest] [--slug <slug>]... [--porcelain]
  (no dir)              <cwd>/.pistack/sessions (also: .pistack, .pistack/, ./.pistack)
  --apply               actually delete (default: dry run)
  --keep-superseded     keep superseded SPEC/REVIEW files (default: delete them)
  --keep-latest         keep the newest file of each session (SPEC or REVIEW,
                        even when the session has no REVIEW)
  --slug <slug>         only the session with this slug (repeatable; directory
                        runs only, not with an explicit report path)

ASK files (YYYY-MM-DD-<slug>-<NNN>-ASK.md) of a deleted session are deleted too.
ARENA files (YYYY-MM-DD-<slug>-<NNN>-ARENA.md) follow the same rule when the slug has a SPEC, REVIEW, or ASK; a lone ARENA is left alone.
--keep-latest / --keep-superseded do not keep ASK files.
A session is kept whole while its newest SPEC (superseded ones aside) is
status: ready or implementing, even when every REVIEW is resolved (not
implemented yet).
A session is kept whole while any ASK of its slug is not status: done
(status: ready, an interview waiting for implementation, is not done).
Exception: a slug with no SPEC and no REVIEW whose ASKs are all done or
abandoned, at least one abandoned, is deleted without a RETRO, but only by a
directory run without --slug. It is kept when any of its ASKs is a phase ASK,
is not in git HEAD, or has uncommitted changes.
A session is deleted only when ../retrospecives has a *-RETRO.md whose
frontmatter slug matches and whose session_date, or the date of one of its
`sessions` ids (<slug>/<date>/<NNN>), matches the session date. The session
date is the earliest SPEC/REVIEW filename date of the slug. There is no flag
to skip this.
When the slug has a RETRO that records a start date later than the session
date (and not after the newest SPEC/REVIEW date), the reason is
`RETRO date mismatch (retro=<date> session=<date>); run fix-retro-start-date.sh`
and a `fix: <slug>: ...` line gives the command (it reports what is left to
distill and does not change the RETRO). cleanup never rewrites a RETRO.
EOF
}

target=""
apply=0
porcelain=0
keep_superseded=0
keep_latest=0
slug_filter=""
slug_filter_set=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply) apply=1 ;;
    --porcelain) porcelain=1 ;;
    --keep-superseded) keep_superseded=1 ;;
    --keep-latest) keep_latest=1 ;;
    --slug)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "--slug needs a non-empty slug" >&2
        exit 1
      fi
      if [[ "$2" == -* ]]; then
        echo "--slug needs a slug, not an option: $2" >&2
        exit 1
      fi
      slug_filter="$slug_filter$2"$'\n'
      slug_filter_set=1
      shift
      ;;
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

# 探索対象の決定
#   - ファイル: 同じディレクトリ・同じ slug のセッション全体（SPEC / REVIEW のどちらでも）
case "${target%/}" in
  "" | .pistack | ./.pistack) target="$PWD/.pistack/sessions" ;;
esac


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
  printf 'cleanup-reviews: %s legacy report(s) ignored in %s\n' "$n" "$d" >&2
}

# 削除前に絶対パスへ畳む。親ディレクトリは残っている前提。
physical_path() {
  local p="$1" parent base
  case "$p" in
    /*) ;;
    *) p="$PWD/$p" ;;
  esac
  parent="${p%/*}"
  base="${p##*/}"
  parent="$(cd "$parent" && pwd -P)"
  printf '%s/%s\n' "$parent" "$base"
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
  if ((slug_filter_set == 1)); then
    echo "--slug cannot be combined with a report path: $target" >&2
    exit 1
  fi
else
  echo "not found: $target" >&2
  exit 1
fi

# --slug が無ければすべての slug、あれば指定した slug だけを対象にする。
slug_selected() { # <slug>
  ((slug_filter_set == 0)) && return 0
  grep -qxF -- "$1" <<<"$slug_filter"
}

files=()
shopt -s nullglob
for f in "$dir"/*-REVIEW.md "$dir"/*-SPEC.md; do
  if is_session_file_name "$f"; then
    if ((dir_mode == 1)) || [[ "$(slug_of "$f")" == "$explicit_slug" ]]; then
      slug_selected "$(slug_of "$f")" || continue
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

# --- ASK: 同じ slug の SPEC / REVIEW があればセッションの一部 ---
# SPEC / REVIEW が1件も無い slug は、ASK だけのセッション候補として別に集める。
# 新形式でない *-ASK.md は無視する。
session_slugs=""
i=0
while ((i < ${#files[@]})); do
  session_slugs="$session_slugs$(slug_of "${files[i]}")"$'\n'
  i=$((i + 1))
done
asks=()
ask_slugs=()
ask_only_files=()
ask_only_file_slugs=()
ask_only_slugs=""
shopt -s nullglob
for a in "$dir"/*-ASK.md "$dir"/*-ARENA.md; do
  base="${a##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(ASK|ARENA)\.md$ ]] || continue
  ask_slug="${BASH_REMATCH[1]}"
  if ((dir_mode == 0)) && [[ "$ask_slug" != "$explicit_slug" ]]; then
    continue
  fi
  slug_selected "$ask_slug" || continue
  if grep -qxF -- "$ask_slug" <<<"$session_slugs"; then
    asks+=("$a")
    ask_slugs+=("$ask_slug")
    continue
  fi
  # ARENA は同じ slug の SPEC / REVIEW / ASK があるセッションにだけ属する。単独の ARENA は触らない。
  [[ "${BASH_REMATCH[2]}" == "ASK" ]] || continue
  ask_only_files+=("$a")
  ask_only_file_slugs+=("$ask_slug")
  if ! grep -qxF -- "$ask_slug" <<<"$ask_only_slugs"; then
    ask_only_slugs="$ask_only_slugs$ask_slug"$'\n'
  fi
done
shopt -u nullglob

if ((${#files[@]} == 0 && ${#ask_only_files[@]} == 0)); then
  if ((slug_filter_set == 1)); then
    echo "no session for --slug $(printf '%s' "$slug_filter" | sed '/^$/d' | paste -sd, -) in $dir"
  else
    echo "no *-SPEC.md / *-REVIEW.md in $dir"
  fi
  exit 0
fi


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

file_total=$((count + ${#asks[@]} + ${#ask_only_files[@]}))

# SPEC / REVIEW のあるセッションの ASK / ARENA の status。ASK の done 判定に使う。
ask_statuses=()
i=0
while ((i < ${#asks[@]})); do
  ask_statuses[i]="$(report_status "${asks[i]}")"
  i=$((i + 1))
done


# RETRO のフロントマターから slug / session_date を読む。session_id は読まない。
retro_fm_field() { # <file> <key>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    fm {
      line = $0
      sub(/\r$/, "", line)
      prefix = key ":"
      if (index(line, prefix) != 1) next
      sub(/^[^:]*:[ \t]*/, "", line)
      sub(/^[ \t]+/, "", line)
      sub(/[ \t]+$/, "", line)
      print line
      exit
    }
  ' "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

# RETRO のフロントマターの sessions 一覧（1行1値）。
retro_fm_list() { # <file> <key>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    !fm { next }
    {
      line = $0
      sub(/\r$/, "", line)
    }
    in_list && line ~ /^[ \t]+-/ {
      sub(/^[ \t]+-[ \t]*/, "", line)
      sub(/[ \t]+$/, "", line)
      print line
      next
    }
    in_list { exit }
    line ~ ("^" key ":[ \t]*$") { in_list = 1 }
  ' "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

# その slug の session_date。SPEC / REVIEW のファイル名日付の最古。
# SPEC / REVIEW が無い ASK だけのセッションは、最古の ASK ファイル名日付を使う。
session_start_date() { # <slug>
  local target="$1" j best="" d
  j=0
  while ((j < count)); do
    if [[ "${slugs[j]}" == "$target" ]]; then
      parse_session "${files[j]}"
      d="$SESSION_DATE"
      if [[ -z "$best" || "$d" < "$best" ]]; then
        best="$d"
      fi
    fi
    j=$((j + 1))
  done
  if [[ -z "$best" ]]; then
    j=0
    while ((j < ${#ask_only_files[@]})); do
      if [[ "${ask_only_file_slugs[j]}" == "$target" ]]; then
        if [[ "${ask_only_files[j]##*/}" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})- ]]; then
          d="${BASH_REMATCH[1]}"
          if [[ -z "$best" || "$d" < "$best" ]]; then
            best="$d"
          fi
        fi
      fi
      j=$((j + 1))
    done
  fi
  printf '%s\n' "$best"
}

# 隣の retrospecives/ を非再帰で読む。ディレクトリが無い・空なら索引は空。
retro_dir="$(dirname "$dir")/retrospecives"
retro_index=""
if [[ -d "$retro_dir" ]]; then
  shopt -s nullglob
  for r in "$retro_dir"/*-RETRO.md; do
    [[ -f "$r" ]] || continue
    rs="$(retro_fm_field "$r" slug)"
    rd="$(retro_fm_field "$r" session_date)"
    [[ -n "$rs" && "$rd" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
    retro_index="${retro_index}${rs}"$'\t'"${rd}"$'\n'
    # sessions の各値 <slug>/<date>/<NNN> の日付も、その slug の振り返り済みの開始日。
    while IFS= read -r rid; do
      [[ -n "$rid" ]] || continue
      rid_rest="${rid%/*}"
      [[ "$rid_rest" != "$rid" ]] || continue
      rid_date="${rid_rest##*/}"
      [[ "$rid_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
      retro_index="${retro_index}${rs}"$'\t'"${rid_date}"$'\n'
    done <<<"$(retro_fm_list "$r" sessions)"
  done
  shopt -u nullglob
fi

# 振り返り済み: 索引に slug と最古 session_date の組がある（sessions の日付を含む）。
session_retro_matches() { # <slug>
  local slug="$1" start
  start="$(session_start_date "$slug")"
  if [[ -z "$start" || -z "$retro_index" ]]; then
    return 1
  fi
  if grep -qxF -- "${slug}"$'\t'"${start}" <<<"$retro_index"; then
    return 0
  fi
  return 1
}

retro_keep_reason="no RETRO for this session; run ichy-retrospective first"

# SPEC / REVIEW のある slug を残す理由。list-retro-targets.sh が
# `ASK not done (status=...)` の形を読むので、前後の形は変えない。
# 未実装（最新の SPEC が ready か implementing）の slug を残す理由
unimplemented_reason() { # <status> <spec path>
  printf 'SPEC not implemented (status=%s; see %s)' "$1" "${2##*/}"
}

ask_not_done_reason() { # <status>
  if [[ "$1" == "abandoned" ]]; then
    printf 'ASK not done (status=abandoned; the slug has a SPEC or REVIEW)'
  else
    printf 'ASK not done (status=%s)' "$1"
  fi
}

# フェーズに分けた ASK か（## 前提 に「- フェーズ:」の行がある）。
is_phase_ask() { # <file>
  awk '
    { sub(/\r$/, "") }
    /^## / { in_sec = ($0 ~ /^## 前提[ \t]*$/); next }
    in_sec && /^[ \t]*-[ \t]*フェーズ[ \t]*(:|：)/ { found = 1; exit }
    END { exit(found ? 0 : 1) }
  ' "$1"
}

# HEAD の内容から戻せない理由を出す。戻せるなら空。読み取りだけで、index も更新しない。
not_restorable_reason() { # <file>
  local phys root rel changes head_blob work_blob
  phys="$(physical_path "$1")"
  if ! root="$(git -C "${phys%/*}" rev-parse --show-toplevel 2>/dev/null)" ||
    [[ "$phys" != "$root"/* ]]; then
    printf 'not in a git repository'
    return 0
  fi
  rel="${phys#"$root"/}"
  if ! head_blob="$(git -C "$root" rev-parse --verify --quiet "HEAD:$rel" 2>/dev/null)"; then
    printf 'not in git HEAD'
    return 0
  fi
  # status は index だけの変更も見る。内容の比較は、status が隠す変更（assume-unchanged など）も見る。
  if ! changes="$(GIT_OPTIONAL_LOCKS=0 git --literal-pathspecs -C "$root" status --porcelain -- "$rel" 2>/dev/null)" ||
    [[ -n "$changes" ]] ||
    ! work_blob="$(git -C "$root" hash-object -- "$rel" 2>/dev/null)" ||
    [[ "$work_blob" != "$head_blob" ]]; then
    printf 'uncommitted changes'
  fi
  return 0
}

# 取りやめた ASK の slug を残す理由を ABANDONED_REASON に入れる。消してよければ空。
abandoned_gate() { # <slug>
  local target="$1" j why
  ABANDONED_REASON=""
  j=0
  while ((j < ${#ask_only_files[@]})); do
    if [[ "${ask_only_file_slugs[j]}" == "$target" ]] && is_phase_ask "${ask_only_files[j]}"; then
      ABANDONED_REASON="abandoned, but a phase ASK is kept (see ${ask_only_files[j]##*/})"
      return 0
    fi
    j=$((j + 1))
  done
  j=0
  while ((j < ${#ask_only_files[@]})); do
    if [[ "${ask_only_file_slugs[j]}" == "$target" ]]; then
      why="$(not_restorable_reason "${ask_only_files[j]}")"
      if [[ -n "$why" ]]; then
        ABANDONED_REASON="abandoned, but cannot be restored from git: $why (see ${ask_only_files[j]##*/})"
        return 0
      fi
    fi
    j=$((j + 1))
  done
}

# rm の直前の再確認。判定の後に変わって消せなくなった理由を ABANDONED_REASON に入れる。
# 消してよければ空。ファイルの集合は、判定時の一覧ではなく今のディレクトリから見る。
abandoned_recheck() { # <slug>
  local target="$1" j f base st now=0 known=0 has_abandoned=0
  ABANDONED_REASON=""
  for f in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md; do
    [[ -e "$f" || -L "$f" ]] || continue
    base="${f##*/}"
    [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(SPEC|REVIEW|ASK)\.md$ ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$target" ]] || continue
    if [[ "${BASH_REMATCH[2]}" != "ASK" ]]; then
      ABANDONED_REASON="changed during cleanup: the slug has a SPEC or REVIEW (see $base)"
      return 0
    fi
    now=$((now + 1))
    st="$(report_status "$f" 2>/dev/null)" || st=""
    if [[ "$st" == "abandoned" ]]; then
      has_abandoned=1
    elif [[ "$st" != "done" ]]; then
      ABANDONED_REASON="changed during cleanup: ASK not done (status=${st:-unknown})"
      return 0
    fi
  done
  j=0
  while ((j < ${#ask_only_files[@]})); do
    if [[ "${ask_only_file_slugs[j]}" == "$target" ]]; then
      known=$((known + 1))
      if [[ ! -f "${ask_only_files[j]}" ]]; then
        ABANDONED_REASON="changed during cleanup: ASK is gone (see ${ask_only_files[j]##*/})"
        return 0
      fi
    fi
    j=$((j + 1))
  done
  if ((now != known)); then
    ABANDONED_REASON="changed during cleanup: ASK files were added"
  elif ((has_abandoned == 0)); then
    ABANDONED_REASON="changed during cleanup: no ASK is abandoned"
  else
    abandoned_gate "$target"
    [[ -z "$ABANDONED_REASON" ]] || ABANDONED_REASON="changed during cleanup: $ABANDONED_REASON"
  fi
}

# その slug の最大日付 E（SPEC / REVIEW。無ければ ASK）と、開始ファイル（開始日の最小 NNN）。
# sets SLUG_END_DATE / SLUG_START_FILE
slug_span() { # <slug> <start date>
  local target="$1" start="$2" j d n kind best_n=""
  SLUG_END_DATE=""
  SLUG_START_FILE=""
  j=0
  while ((j < count)); do
    if [[ "${slugs[j]}" == "$target" ]]; then
      parse_session "${files[j]}"
      d="$SESSION_DATE"
      n=$((10#$SESSION_SEQ))
      if [[ -z "$SLUG_END_DATE" || "$d" > "$SLUG_END_DATE" ]]; then
        SLUG_END_DATE="$d"
      fi
      if [[ "$d" == "$start" ]] && { [[ -z "$best_n" ]] || ((n < best_n)); }; then
        best_n="$n"
        SLUG_START_FILE="${files[j]}"
      fi
    fi
    j=$((j + 1))
  done
  if [[ -z "$SLUG_END_DATE" ]]; then
    j=0
    while ((j < ${#ask_only_files[@]})); do
      if [[ "${ask_only_file_slugs[j]}" == "$target" ]] &&
        [[ "${ask_only_files[j]##*/}" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-.*-([0-9]+)-ASK\.md$ ]]; then
        d="${BASH_REMATCH[1]}"
        n=$((10#${BASH_REMATCH[2]}))
        if [[ -z "$SLUG_END_DATE" || "$d" > "$SLUG_END_DATE" ]]; then
          SLUG_END_DATE="$d"
        fi
        if [[ "$d" == "$start" ]] && { [[ -z "$best_n" ]] || ((n < best_n)); }; then
          best_n="$n"
          SLUG_START_FILE="${ask_only_files[j]}"
        fi
      fi
      j=$((j + 1))
    done
  fi
}

# RETRO ゲート。振り返り済みなら RETRO_REASON を空に、そうでなければ理由を入れる。
# 記録済みの開始日 d が S < d <= E にあれば date mismatch（記録した d の最小）、無ければ no RETRO。
# mismatch の slug は fix 行のために覚える。
mismatch_slugs=""
mismatch_info=""
retro_gate() { # <slug>
  local slug="$1" start d min=""
  RETRO_REASON=""
  if session_retro_matches "$slug"; then
    return 0
  fi
  RETRO_REASON="$retro_keep_reason"
  start="$(session_start_date "$slug")"
  [[ -n "$start" && -n "$retro_index" ]] || return 0
  slug_span "$slug" "$start"
  [[ -n "$SLUG_END_DATE" ]] || return 0
  while IFS=$'\t' read -r rs d; do
    [[ "$rs" == "$slug" ]] || continue
    if [[ "$d" > "$start" && ! "$d" > "$SLUG_END_DATE" ]]; then
      if [[ -z "$min" || "$d" < "$min" ]]; then min="$d"; fi
    fi
  done <<<"$retro_index"
  [[ -n "$min" ]] || return 0
  RETRO_REASON="RETRO date mismatch (retro=$min session=$start); run fix-retro-start-date.sh"
  if ! grep -qxF -- "$slug" <<<"$mismatch_slugs"; then
    mismatch_slugs="$mismatch_slugs$slug"$'\n'
    mismatch_info="$mismatch_info$slug"$'\t'"$min"$'\t'"$start"$'\t'"$SLUG_START_FILE"$'\n'
  fi
}


# セッション（slug）単位のブロック理由を配列から求める。
# SESSION_BLOCKER: 未解決 REVIEW のパス（あれば）
# SESSION_SPEC_ONLY: REVIEW が無く、superseded でない SPEC が残る
# SESSION_PENDING: 最新ファイルが superseded でない SPEC（未レビュー）
# SESSION_ASK_NOT_DONE: 同じ slug の done でない ASK の status（空なら unknown）
# SESSION_UNIMPLEMENTED: 解決済みで未実装の、status: ready か implementing の最新 SPEC のパス
# SESSION_UNIMPLEMENTED_STATUS: その SPEC の status
session_block() { # <slug>
  local target_slug="$1" j has_review=0 newest_i="" spec_i="" all_sup=1
  SESSION_BLOCKER=""
  SESSION_SPEC_ONLY=""
  SESSION_PENDING=""
  SESSION_ASK_NOT_DONE=""
  SESSION_UNIMPLEMENTED=""
  SESSION_UNIMPLEMENTED_STATUS=""
  j=0
  while ((j < ${#asks[@]})); do
    if [[ "${ask_slugs[j]}" == "$target_slug" ]] && [[ "$(kind_tag "${asks[j]}")" == "ASK" ]] &&
      [[ "${ask_statuses[j]}" != "done" ]]; then
      SESSION_ASK_NOT_DONE="${ask_statuses[j]:-unknown}"
      break
    fi
    j=$((j + 1))
  done
  j=0
  while ((j < count)); do
    if [[ "${slugs[j]}" == "$target_slug" ]] && [[ "${kinds[j]}" == "REVIEW" ]]; then
      has_review=1
      if ((resolved[j] == 0)); then
        SESSION_BLOCKER="${files[j]}"
        return 0
      fi
    fi
    j=$((j + 1))
  done
  j=0
  while ((j < count)); do
    if [[ "${slugs[j]}" == "$target_slug" ]]; then
      if [[ -z "$newest_i" ]] || is_newer "${files[j]}" "${files[newest_i]}"; then
        newest_i=$j
      fi
      if [[ "${kinds[j]}" == "SPEC" ]] && [[ "${statuses[j]}" != "superseded" ]]; then
        all_sup=0
        if [[ -z "$spec_i" ]] || is_newer "${files[j]}" "${files[spec_i]}"; then
          spec_i=$j
        fi
      fi
    fi
    j=$((j + 1))
  done
  if ((has_review == 0)); then
    if ((all_sup == 0)); then
      SESSION_SPEC_ONLY=1
    fi
    return 0
  fi
  if [[ -n "$newest_i" ]] && [[ "${kinds[newest_i]}" == "SPEC" ]] &&
    [[ "${statuses[newest_i]}" != "superseded" ]]; then
    SESSION_PENDING="${files[newest_i]}"
  fi
  # 未レビューの SPEC があるときは入れない（--keep-latest の動作を変えない）
  if [[ -z "$SESSION_PENDING" && -n "$spec_i" ]]; then
    case "${statuses[spec_i]}" in
      ready | implementing)
        SESSION_UNIMPLEMENTED="${files[spec_i]}"
        SESSION_UNIMPLEMENTED_STATUS="${statuses[spec_i]}"
        ;;
    esac
  fi
  return 0
}

deletable=()
# 取りやめた ASK の slug（1行1件）とファイル数。rm の直前に見直すので deletable とは分ける。
abandoned_slugs=""
abandoned_total=0
printf '# dir: %s (%s)\n' "$dir" "$([[ $apply -eq 1 ]] && echo apply || echo dry-run)"

i=0
while ((i < count)); do
  f="${files[i]}"
  if skip_if_held "${slugs[i]}" "$f"; then
    i=$((i + 1))
    continue
  fi
  kind="${kinds[i]}"
  st="${statuses[i]}"
  total=""
  open=""
  unclosed=0
  if [[ "$kind" == "REVIEW" ]]; then
    read -r total open unclosed _blocking <<<"$(findings_summary "$f")"
  fi
  reason=""
  session_block "${slugs[i]}"
  blocker="$SESSION_BLOCKER"
  pending_spec="$SESSION_PENDING"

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
  elif [[ -n "$SESSION_SPEC_ONLY" ]] && ((keep_latest == 0)); then
    # --keep-latest は SPEC のみのセッションにも効く（最新1件だけ残す）
    reason="spec only; no REVIEW in session"
  elif [[ -n "$pending_spec" ]] && ((keep_latest == 0)); then
    # 解決済み REVIEW より後に作られた未レビューの SPEC は消さない（セッションごと残す）
    if [[ "$pending_spec" == "$f" ]]; then
      reason="newer SPEC pending review"
    else
      reason="session has newer SPEC pending review (see ${pending_spec##*/})"
    fi
  elif [[ -n "$SESSION_UNIMPLEMENTED" ]]; then
    reason="$(unimplemented_reason "$SESSION_UNIMPLEMENTED_STATUS" "$SESSION_UNIMPLEMENTED")"
  elif [[ -n "$SESSION_ASK_NOT_DONE" ]]; then
    # 対話が未完了の ASK があるセッションは、履歴のフラグに関係なく丸ごと残す
    reason="$(ask_not_done_reason "$SESSION_ASK_NOT_DONE")"
  elif [[ "$st" == "superseded" ]] && ((keep_superseded)); then
    reason="superseded; kept by --keep-superseded"
  elif ((keep_latest)) && ((newest[i] == i)); then
    reason="newest file for this session (--keep-latest)"
  else
    retro_gate "${slugs[i]}"
    reason="$RETRO_REASON"
  fi

  if ((porcelain)); then
    [[ -n "$reason" ]] || deletable+=("$f")
    porcelain_row "$([[ -z "$reason" ]] && echo DELETE || echo KEEP)" "${slugs[i]}" "$kind" "$f" "$reason"
  elif [[ -z "$reason" ]]; then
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

# ASK はセッションが解決済みなら削除する。--keep-latest / --keep-superseded は
# SPEC / REVIEW の履歴用なので、ASK には掛けない（内容は RETRO に移っている前提）。
i=0
while ((i < ${#asks[@]})); do
  a="${asks[i]}"
  if skip_if_held "${ask_slugs[i]}" "$a"; then
    i=$((i + 1))
    continue
  fi
  st="${ask_statuses[i]}"
  session_block "${ask_slugs[i]}"
  reason=""
  if [[ -n "$SESSION_BLOCKER" ]]; then
    reason="session unresolved (see ${SESSION_BLOCKER##*/})"
  elif [[ -n "$SESSION_SPEC_ONLY" ]]; then
    reason="spec only; no REVIEW in session"
  elif [[ -n "$SESSION_PENDING" ]]; then
    reason="session has newer SPEC pending review (see ${SESSION_PENDING##*/})"
  elif [[ -n "$SESSION_UNIMPLEMENTED" ]]; then
    reason="$(unimplemented_reason "$SESSION_UNIMPLEMENTED_STATUS" "$SESSION_UNIMPLEMENTED")"
  elif [[ -n "$SESSION_ASK_NOT_DONE" ]]; then
    reason="$(ask_not_done_reason "$SESSION_ASK_NOT_DONE")"
  else
    retro_gate "${ask_slugs[i]}"
    reason="$RETRO_REASON"
  fi
  if ((porcelain)); then
    [[ -n "$reason" ]] || deletable+=("$a")
    porcelain_row "$([[ -z "$reason" ]] && echo DELETE || echo KEEP)" "${ask_slugs[i]}" "$(kind_tag "$a")" "$a" "$reason"
  elif [[ -z "$reason" ]]; then
    deletable+=("$a")
    printf 'DELETE [%s][%-10s] %s\n' "$(kind_tag "$a")" "$st" "$a"
  else
    printf 'KEEP   [%s][%-10s] %s  <- %s\n' "$(kind_tag "$a")" "${st:-unknown}" "$a" "$reason"
  fi
  i=$((i + 1))
done

# SPEC / REVIEW が1件も無い slug は、すべての ASK が done のときだけセッションとして扱う。
# 開始日は最古の ASK ファイル名日付。RETRO の有無は通常セッションと同じゲートで見る。
# 取りやめた ASK を含む slug は、--slug の無いディレクトリ実行に限り abandoned_gate で見る。
if [[ -n "$ask_only_slugs" ]]; then
  while IFS= read -r ask_only_slug; do
    [[ -n "$ask_only_slug" ]] || continue
    reason=""
    has_abandoned=0
    i=0
    while ((i < ${#ask_only_files[@]})); do
      if [[ "${ask_only_file_slugs[i]}" == "$ask_only_slug" ]]; then
        st="$(report_status "${ask_only_files[i]}")"
        if [[ "$st" == "abandoned" ]] && ((dir_mode == 1 && slug_filter_set == 0)); then
          has_abandoned=1
        elif [[ "$st" != "done" ]]; then
          reason="ASK not done (status=${st:-unknown})"
          break
        fi
      fi
      i=$((i + 1))
    done
    saved_mismatch_slugs="$mismatch_slugs"
    saved_mismatch_info="$mismatch_info"
    emitted=0
    if [[ -z "$reason" ]] && ((has_abandoned == 1)); then
      abandoned_gate "$ask_only_slug"
      reason="$ABANDONED_REASON"
    elif [[ -z "$reason" ]]; then
      retro_gate "$ask_only_slug"
      reason="$RETRO_REASON"
    fi
    i=0
    while ((i < ${#ask_only_files[@]})); do
      a="${ask_only_files[i]}"
      if [[ "${ask_only_file_slugs[i]}" != "$ask_only_slug" ]]; then
        i=$((i + 1))
        continue
      fi
      if skip_if_held "$ask_only_slug" "$a"; then
        i=$((i + 1))
        continue
      fi
      emitted=1
      st="$(report_status "$a")"
      if [[ -z "$reason" ]]; then
        if ((has_abandoned == 1)); then
          abandoned_total=$((abandoned_total + 1))
          grep -qxF -- "$ask_only_slug" <<<"$abandoned_slugs" ||
            abandoned_slugs="$abandoned_slugs$ask_only_slug"$'\n'
        else
          deletable+=("$a")
        fi
      fi
      if ((porcelain)); then
        porcelain_row "$([[ -z "$reason" ]] && echo DELETE || echo KEEP)" "$ask_only_slug" "$(kind_tag "$a")" "$a" "$reason"
      elif [[ -z "$reason" ]]; then
        printf 'DELETE [%s][%-10s] %s\n' "$(kind_tag "$a")" "$st" "$a"
      else
        printf 'KEEP   [%s][%-10s] %s  <- %s\n' "$(kind_tag "$a")" "${st:-unknown}" "$a" "$reason"
      fi
      i=$((i + 1))
    done
    # 全ファイルが SKIP [busy] なら、この slug の fix 行は出さない。
    if ((emitted == 0)); then
      mismatch_slugs="$saved_mismatch_slugs"
      mismatch_info="$saved_mismatch_info"
    fi
  done <<<"$ask_only_slugs"
fi

if ((porcelain)); then
  # 要約行は stderr に出し、stdout は行だけにする
  exec 3>&1 1>&2
fi

fix_script="$(cd "${BASH_SOURCE[0]%/*}/../../ichy-retrospective/scripts" 2>/dev/null && pwd)/fix-retro-start-date.sh"
while IFS=$'\t' read -r m_slug m_retro m_start m_file; do
  [[ -n "$m_slug" ]] || continue
  m_abs="$m_file"
  [[ "$m_abs" == /* ]] || m_abs="$(cd "$(dirname "$m_file")" && pwd)/$(basename "$m_file")"
  echo "fix: $m_slug: RETRO start date $m_retro -> $m_start: bash $fix_script $m_abs"
done <<<"$mismatch_info"

delete_total=$((${#deletable[@]} + abandoned_total))
if ((delete_total == 0)); then
  echo "nothing to delete ($file_total file(s) checked)"
  exit 0
fi

if ((apply == 0)); then
  echo "dry run: $delete_total file(s) would be deleted; re-run with --apply"
  exit 0
fi

deleted=0
repo_root=""
if repo_root="$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)"; then
  :
else
  repo_root=""
fi
rels=()

# HEAD にある削除対象の、リポジトリ相対パスを REL に入れる（コミットの対象）。無ければ空。
set_rel() { # <file>
  local phys
  REL=""
  [[ -n "$repo_root" ]] || return 0
  phys="$(physical_path "$1")"
  case "$phys" in
    "$repo_root"/*)
      # index にだけあるファイルは削除をコミットできないので、HEAD にあるものだけを追跡済みとみなす。
      if git -C "$repo_root" cat-file -e "HEAD:${phys#"$repo_root"/}" 2>/dev/null; then
        REL="${phys#"$repo_root"/}"
      fi
      ;;
  esac
}

delete_file() { # <file> <rel>
  if rm -f -- "$1"; then
    deleted=$((deleted + 1))
    if [[ -n "$2" ]]; then
      rels+=("$2")
    fi
  else
    echo "failed to delete: $1" >&2
  fi
}

i=0
while ((i < ${#deletable[@]})); do
  set_rel "${deletable[i]}"
  delete_file "${deletable[i]}" "$REL"
  i=$((i + 1))
done

# 残すことになった行を出す。porcelain の行は、要約と違って元の stdout（fd 3）に出す。
emit_late_row() { # <slug> <file> <reason>
  if skip_if_held "$1" "$2"; then
    return 0
  fi
  if ((porcelain)); then
    porcelain_row KEEP "$1" ASK "$2" "$3"
  else
    printf 'KEEP   [ASK][%-10s] %s  <- %s\n' "$(report_status "$2" 2>/dev/null || true)" "$2" "$3"
  fi
}

while IFS= read -r ab_slug; do
  [[ -n "$ab_slug" ]] || continue
  ab_files=()
  ab_rels=()
  i=0
  while ((i < ${#ask_only_files[@]})); do
    if [[ "${ask_only_file_slugs[i]}" == "$ab_slug" ]]; then
      # 見直しと rm の間を空けないよう、コミット用のパスは先に求める。
      set_rel "${ask_only_files[i]}"
      ab_files+=("${ask_only_files[i]}")
      ab_rels+=("$REL")
    fi
    i=$((i + 1))
  done
  abandoned_recheck "$ab_slug"
  # claim は最後に見る。見直しの途中で始まった作業も拾うため。
  claim_classify "$(claim_file_for_sessions "$dir" "$ab_slug")"
  if [[ "$CLAIM_STATE" == "held" && -z "$ABANDONED_REASON" ]]; then
    ABANDONED_REASON="changed during cleanup: claimed by $(claim_holder)"
  fi
  i=0
  while ((i < ${#ab_files[@]})); do
    if [[ -z "$ABANDONED_REASON" ]]; then
      delete_file "${ab_files[i]}" "${ab_rels[i]}"
    elif ((porcelain)); then
      emit_late_row "$ab_slug" "${ab_files[i]}" "$ABANDONED_REASON" >&3
    else
      emit_late_row "$ab_slug" "${ab_files[i]}" "$ABANDONED_REASON"
    fi
    i=$((i + 1))
  done
done <<<"$abandoned_slugs"
echo "deleted $deleted file(s); $((file_total - deleted)) left in $dir"
if ((${#rels[@]} > 0)); then
  commit_msg='chore(cleanup): 完了した ichy セッションを削除'
  if commit_out="$(git --literal-pathspecs -C "$repo_root" commit -m "$commit_msg" -- "${rels[@]}" 2>&1)"; then
    printf 'committed %s deletion(s) in %s\n' "${#rels[@]}" "$repo_root"
  else
    one_line="$(printf '%s' "$commit_out" | tr '\n' ' ' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    printf 'cleanup-reviews: commit failed: %s\n' "$one_line" >&2
    exit 1
  fi
fi
