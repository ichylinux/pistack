#!/usr/bin/env bash
# Create or extend the RETRO record of one title (slug) and print its absolute path.
#
#   new-retro-file.sh <YYYY-MM-DD-<slug>-<NNN>-SPEC.md|...-REVIEW.md> [--force] [--porcelain]
#
# --porcelain replaces the path on stdout with one machine-readable line:
#   status=<created|appended|skipped> TAB slug=<slug> TAB path=<absolute path>
#   TAB next_decision=D-NNN
# (--force that rewrites a recorded session is created). next_decision is the
# number to give the first decision written now: the largest ### D-### under
# ## 決定と理由 outside code fences and comments, plus one. An untouched
# template block (### D-001 <決定の一行>) does not count. An append also prints
# next-decision: D-NNN on stderr, with or without --porcelain.
#
# One title = one RETRO. Sessions of the same slug share one file:
# <first-session-date>-<slug>-RETRO.md. The session starts on the earliest
# filename date of the SPEC / REVIEW files that exist for the slug, at the lowest
# NNN SPEC or REVIEW on that date. The file passed in only names the slug and the
# sessions directory; it never changes the start date. Every existing file of the
# slug is one session. An ASK is material and does not set the date, the title,
# or the NNN. A slug with no SPEC and no REVIEW (an ASK-only session) starts on
# its earliest ASK date, and the lowest NNN ASK on that date is its start file.
# Files added after the RETRO was written: a SPEC / REVIEW dated after B (the
# latest of the RETRO's `date` and its recorded start dates) is appended as a
# later session (`append:` plus `later-work: ...` on stderr). Not with --force.
# Location: the `retrospecives` directory next to the session directory
# (<cwd>/.pistack/sessions -> <cwd>/.pistack/retrospecives). The session
# directory must be a real `<...>/.pistack/sessions`, so the record can never be
# written outside a `.pistack/` namespace.
# The RETRO does not record session file paths or names. Cleanup deletes those
# files, and the record has to stay readable without them.
# Each session is identified by `session_id` `<slug>/<session date>/<lowest NNN
# SPEC or REVIEW>`. The RETRO keeps `session_id` (its first session) and
# `sessions` (every session it records). `session_date` and the file name are
# the earliest start date among them.
# - No RETRO of the slug: a new one is created (also after ichy-adr deleted the
#   evaluated RETRO).
# - The session is recorded: kept as is, `skip (exists): <path>` on stderr.
#   --force rewrites it only when the RETRO records that session alone; a RETRO
#   that records two or more sessions is `refusing to overwrite a merged RETRO`.
# - The session is not recorded: appended (`append: <path>` on stderr). The
#   earlier content stays; `sessions` gains the id, and the session section
#   gains `- 追記したセッションの開始日: <date>`. An earlier start date renames
#   the RETRO to that date and moves `session_date` and `session_id` to it.
# - Two or more RETROs of the slug (split by date by an older version): merged
#   into the oldest first (`merge: <from> -> <into>` on stderr). Bodies are
#   joined section by section, oldest first, later decisions are renumbered
#   after the highest D-### (with their references in the same decision
#   section; untouched template decisions are dropped), and the other files are
#   removed. Text outside sections, and files without sections, are kept after
#   the oldest file's text outside sections. Code fences are copied as is.
#   --force on split RETROs merges first and then refuses.
# A session is recorded when an id matches exactly, or when a lower NNN was
# added on the same date while the recorded start SPEC or REVIEW is still
# present. A RETRO without `sessions` and `session_id` (the old form) is matched
# by the intersection of its `sources`; when merged or appended it is recorded
# as `<slug>/<session_date>/0` (start file unknown), and while its `sources`
# remain, that session is still matched by them. Merging keeps the union of
# the `sources` of all merged RETROs. New RETROs do not write
# `sources`. Once the recorded start file is gone, the remainder is another
# session and is appended.
# The next --force on an old RETRO writes `session_id` from the recorded
# session date and the lowest NNN SPEC or REVIEW on that date. That file is
# sought across the slug, not only on the target's date. When that date has no
# such file left, the identifier and the session date move together to the
# current lowest NNN. It does not write the file list back.
# The script never deletes session files. It removes only RETROs it merged.
# The script creates the retrospecives directory (mode 700 only when this
# process creates it) and the file (mode 600). It refuses symlinks.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create or extend the RETRO record of one title and print its absolute path.

  new-retro-file.sh <session file> [--force] [--porcelain]

  <session file>  YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md
                  (or -ASK.md when the slug has no SPEC and no REVIEW)
  --force         overwrite the existing RETRO of the same session, only when
                  it records that session alone (a merged RETRO is rejected)

One title (slug) = one RETRO: <first-session-date>-<slug>-RETRO.md under the
`retrospecives` directory next to the session directory. The session starts
on the earliest SPEC / REVIEW date that exists for the slug, at the lowest NNN
on that date (an ASK does not set the date, the title, or the NNN); the file you
pass only names the slug. All existing files are one session. A SPEC / REVIEW
dated after the RETRO's creation date and recorded start dates is appended as a
later session, appended to the same RETRO (`append: <path>` and
`later-work: ...`); an earlier start date renames the RETRO to that date. Split RETROs of the slug are merged
into the oldest first (`merge: <from> -> <into>`). The session file must live
in <...>/.pistack/sessions.

The RETRO does not record session file paths. A session is identified by
`session_id` (`<slug>/<session date>/<lowest NNN>`); the RETRO lists the ids it
records in `sessions`, and the first id is fixed by the first run. The same
session is a listed id, or a lower NNN on the same date while
the recorded start SPEC or REVIEW is still present.
A RETRO without `session_id` (the old form) is matched by the intersection of its `sources`.
EOF
}

force=0
porcelain=0
target=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)
      force=1
      shift
      ;;
    --porcelain)
      porcelain=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --*)
      echo "new-retro-file: unknown option: $1" >&2
      usage
      exit 2
      ;;
    *)
      if [[ -n "$target" ]]; then
        echo "new-retro-file: unexpected argument: $1" >&2
        exit 2
      fi
      target="$1"
      shift
      ;;
  esac
done

# 決定と理由の、コードフェンスとコメントの外の ### D-### の最大 + 1（手つかずの雛形は数えない）
next_decision() { # <retro>
  awk '
    BEGIN { max = 0; region = "" }
    {
      sub(/\r$/, "")
      if (region == "comment") { if ($0 ~ /-->/) region = ""; next }
      if (region == "fence") { if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) region = ""; next }
      if ($0 ~ /^[ \t]*(`{3,}|~{3,})/) { region = "fence"; next }
      if ($0 ~ /<!--/) { if ($0 !~ /-->/) region = "comment"; next }
      if ($0 ~ /^## /) { in_dec = ($0 ~ /^## 決定と理由[ \t]*$/); next }
      if (in_dec && $0 ~ /^### D-[0-9]+/) {
        if ($0 ~ /^### D-[0-9]+[ \t]+<決定の一行>[ \t]*$/) next
        n = $0
        sub(/^### D-/, "", n)
        sub(/[^0-9].*$/, "", n)
        if (n + 0 > max) max = n + 0
      }
    }
    END { printf "D-%03d\n", max + 1 }
  ' "$1"
}

print_result() { # <created|appended|skipped> <retro>
  if ((porcelain == 1)); then
    printf 'status=%s\tslug=%s\tpath=%s\tnext_decision=%s\n' "$1" "$slug" "$2" "$(next_decision "$2")"
  else
    printf '%s\n' "$2"
  fi
}

[[ -n "$target" ]] || { usage; exit 2; }
[[ -f "$target" ]] || {
  echo "new-retro-file: not found: $target" >&2
  exit 1
}

base="${target##*/}"
[[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || {
  echo "new-retro-file: not a session name: $target (expected YYYY-MM-DD-<slug>-<NNN>-SPEC.md, -REVIEW.md, or -ASK.md)" >&2
  exit 1
}
target_date="${BASH_REMATCH[1]}"
slug="${BASH_REMATCH[2]}"
target_kind="${BASH_REMATCH[4]}"

session_dir="$(cd "$(dirname "$target")" && pwd)"
# symlink と .pistack/ 外を弾く。cd は論理パスなので、リンクは -L で先に見る。
session_dir_phys="$(cd "$(dirname "$target")" && pwd -P)"
session_parent="$(dirname "$session_dir")"
session_parent_phys="$(dirname "$session_dir_phys")"
[[ -L "$session_parent" ]] && {
  echo "new-retro-file: refusing symlink: $session_parent" >&2
  exit 1
}
[[ -L "$session_dir" ]] && {
  echo "new-retro-file: refusing symlink: $session_dir" >&2
  exit 1
}
if [[ "${session_dir##*/}" != "sessions" || "${session_parent##*/}" != ".pistack" ||
  "${session_dir_phys##*/}" != "sessions" || "${session_parent_phys##*/}" != ".pistack" ]]; then
  echo "new-retro-file: not under .pistack/sessions: $target" >&2
  exit 1
fi

# 同じ slug のファイル。date, nnn, kind, path。
catalog=""
shopt -s nullglob
for f in "$session_dir"/*-SPEC.md "$session_dir"/*-REVIEW.md "$session_dir"/*-ASK.md; do
  b="${f##*/}"
  [[ "$b" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || continue
  [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
  catalog="$catalog${BASH_REMATCH[1]}"$'\t'"$((10#${BASH_REMATCH[3]}))"$'\t'"${BASH_REMATCH[4]}"$'\t'"$f"$'\n'
done
shopt -u nullglob

# セッション開始日は、その slug に現存する SPEC / REVIEW の最古の日付。
# その日の SPEC / REVIEW の最小 NNN が開始点。現存するファイルは1セッション。
# 渡されたファイルは slug と sessions ディレクトリの特定にだけ使う。
# SPEC / REVIEW が1件も無いセッション（ASK だけ）は、最古の ASK 日付と、その日の最小 NNN の ASK。
ask_only=0
session_start=""
first=""
first_seq=""
sources=""
while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" ]] || continue
  [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || continue
  if [[ -z "$session_start" || "$d" < "$session_start" ]]; then
    session_start="$d"
  fi
done <<<"$catalog"
if [[ -z "$session_start" ]]; then
  ask_only=1
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    [[ "$kind" == "ASK" ]] || continue
    if [[ -z "$session_start" || "$d" < "$session_start" ]]; then
      session_start="$d"
    fi
  done <<<"$catalog"
  if [[ "$target_kind" != "ASK" ]]; then
    echo "new-retro-file: no session file found for slug: $slug in $session_dir" >&2
    exit 1
  fi
fi
if [[ "$target_kind" == "ASK" && "$ask_only" -eq 0 ]]; then
  echo "new-retro-file: an ASK does not start a session when SPEC or REVIEW exists: $target" >&2
  exit 1
fi

while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" ]] || continue
  [[ -n "$session_start" ]] || continue
  sources="$sources$path"$'\n'
  if [[ "$kind" == "ASK" ]]; then
    # ASK が開始ファイルになるのは、SPEC / REVIEW が1件も無いセッションだけ。
    [[ "$ask_only" -eq 1 ]] || continue
  fi
  [[ "$d" == "$session_start" ]] || continue
  if [[ -z "$first" ]] || ((n < first_seq)); then
    first="$path"
    first_seq="$n"
  fi
done <<<"$catalog"
first_date="$session_start"

[[ -n "$first" ]] || {
  echo "new-retro-file: no session file found for slug: $slug in $session_dir" >&2
  exit 1
}

yaml_escape() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# 既存 RETRO の frontmatter から一覧（sources / sessions。1行1値）か単一フィールドを読む。
retro_frontmatter_field() { # <retro> <sources|field name>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    !fm { next }
    (key == "sources" || key == "sessions") && index($0, key ":") == 1 && $0 ~ /^[a-z_]+:[[:space:]]*\r?$/ { in_sources = 1; next }
    in_sources && /^[[:space:]]+-[[:space:]]*/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[[:space:]]+-[[:space:]]*/, "", line)
      print line
      next
    }
    in_sources { exit }
    index($0, key ":") == 1 {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[^:]*:[[:space:]]*/, "", line)
      print line
      exit
    }
  ' "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g' -e 's/\\\\/\\/g'
}

retro_dir="$session_parent/retrospecives"
retro="$retro_dir/$first_date-$slug-RETRO.md"
# セッションの識別子。開始点（slug / セッション開始日 / SPEC・REVIEW の最小 NNN）から作るが、
# 既存 RETRO があればそちらの値を正とする（開始ファイルが残っていれば変わらない）。
session_id="$slug/$first_date/$first_seq"
session_date="$first_date"

[[ -L "$retro_dir" ]] && {
  echo "new-retro-file: refusing symlink: $retro_dir" >&2
  exit 1
}

# 既存 RETRO がこのセッションのものかを判定する。
# session_id があるときは、完全一致か、同じ開始日でより小さい NNN の開始ファイルが
# まだ残っているか（開始点が同じ日付で下がった場合）。
# session_id が無い旧 RETRO だけ、記録済み sources の交差で判定する。
# 新しい RETRO には sources を書かない。
retro_sources_intersect() { # <retro>
  local existing_source
  while IFS= read -r existing_source; do
    [[ -n "$existing_source" ]] || continue
    if printf '%s' "$sources" | grep -qxF -- "$existing_source"; then
      return 0
    fi
  done <<<"$(retro_frontmatter_field "$1" sources)"
  return 1
}

# session_id は <slug>/<YYYY-MM-DD>/<NNN>。右から日付と NNN を取る。
session_id_parts() { # <session_id> ; sets id_date / id_nnn
  local id="$1" rest
  id_date=""
  id_nnn=""
  [[ -n "$id" ]] || return 1
  id_nnn="${id##*/}"
  rest="${id%/*}"
  [[ "$rest" != "$id" ]] || return 1
  id_date="${rest##*/}"
  [[ "$id_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || return 1
  [[ "$id_nnn" =~ ^[0-9]+$ ]] || return 1
  id_nnn=$((10#$id_nnn))
  return 0
}

# その日付と NNN の SPEC / REVIEW がまだセッションにあるか。
start_file_present() { # <date> <nnn>
  local rd rn rk rp
  while IFS=$'\t' read -r rd rn rk rp; do
    [[ "$rk" == "SPEC" || "$rk" == "REVIEW" ]] || {
      [[ "$ask_only" -eq 1 && "$rk" == "ASK" ]] || continue
    }
    [[ "$rd" == "$1" ]] || continue
    if [[ "$rn" -eq "$2" ]]; then
      return 0
    fi
  done <<<"$catalog"
  return 1
}

# RETRO の記録済みセッション開始日。frontmatter の session_date、無ければファイル名の日付。
retro_date_of() { # <retro>
  local sd b
  sd="$(retro_frontmatter_field "$1" session_date | sed -n '1p')"
  if [[ ! "$sd" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
    b="${1##*/}"
    sd="${b:0:10}"
  fi
  printf '%s\n' "$sd"
}

# RETRO に記録済みのセッション（1行1つの session_id）。sessions、無ければ session_id。
# どちらも無い旧 RETRO は <slug>/<session_date>/0（開始ファイル不明の印）とする。
retro_recorded_ids() { # <retro>
  local ids
  ids="$(retro_frontmatter_field "$1" sessions | sed '/^$/d')"
  if [[ -z "$ids" ]]; then
    ids="$(retro_frontmatter_field "$1" session_id | sed -n '1p')"
  fi
  if [[ -z "$ids" ]]; then
    ids="$slug/$(retro_date_of "$1")/0"
  fi
  printf '%s\n' "$ids"
}

# 既存 RETRO に、このセッションが記録済みか。
# sessions / session_id の完全一致か、同じ開始日でより小さい NNN が後から足され、
# 記録済みの開始ファイルがまだ残っているとき。
# sessions も session_id も無い旧 RETRO だけ、記録済み sources の交差で判定する。
retro_has_session() { # <retro>
  local ids cand_id
  ids="$(retro_frontmatter_field "$1" sessions | sed '/^$/d')"
  if [[ -z "$ids" ]]; then
    ids="$(retro_frontmatter_field "$1" session_id | sed -n '1p')"
  fi
  if [[ -z "$ids" ]]; then
    retro_sources_intersect "$1"
    return
  fi
  while IFS= read -r cand_id; do
    [[ -n "$cand_id" ]] || continue
    [[ "$cand_id" == "$session_id" ]] && return 0
  done <<<"$ids"
  # 旧 RETRO を統合・追記すると、元のセッションは開始ファイル不明の <slug>/<date>/0 になる。
  # その RETRO に sources が残っていれば、元のセッションは引き続き sources の交差で判定する。
  if grep -q '/0$' <<<"$ids" && retro_sources_intersect "$1"; then
    return 0
  fi
  while IFS= read -r cand_id; do
    [[ -n "$cand_id" ]] || continue
    session_id_parts "$cand_id" || continue
    [[ "$id_date" == "$first_date" ]] || continue
    ((id_nnn > first_seq)) || continue
    start_file_present "$id_date" "$id_nnn" || continue
    return 0
  done <<<"$ids"
  return 1
}

# frontmatter を写し、slug / session_date / session_id / sessions だけを差し替える。
# 旧 sources を渡したときは sources も差し替える（空なら元の行のまま）。
# 値は環境変数で渡す（awk -v はバックスラッシュを解釈するため）。
rewrite_frontmatter() { # <retro> <session_date> <session_id> <ids (1行1つ)> [<sources (1行1つ)>]
  local ids_yaml="" src_yaml="" one
  while IFS= read -r one; do
    [[ -n "$one" ]] || continue
    ids_yaml="$ids_yaml  - \"$(yaml_escape "$one")\""$'\n'
  done <<<"$4"
  while IFS= read -r one; do
    [[ -n "$one" ]] || continue
    src_yaml="$src_yaml  - \"$(yaml_escape "$one")\""$'\n'
  done <<<"${5:-}"
  FM_SLUG="$(yaml_escape "$slug")" FM_DATE="$2" FM_ID="$(yaml_escape "$3")" FM_IDS="$ids_yaml" FM_SRC="$src_yaml" awk '
    function emit() {
      if (done) return
      done = 1
      printf "slug: \"%s\"\n", ENVIRON["FM_SLUG"]
      printf "session_date: %s\n", ENVIRON["FM_DATE"]
      printf "session_id: \"%s\"\n", ENVIRON["FM_ID"]
      printf "sessions:\n%s", ENVIRON["FM_IDS"]
      if (ENVIRON["FM_SRC"] != "") printf "sources:\n%s", ENVIRON["FM_SRC"]
    }
    NR == 1 && /^---\r?$/ { fm = 1; print "---"; next }
    NR == 1 { print "---"; emit(); print "---"; exit }
    fm && /^---\r?$/ { emit(); print "---"; exit }
    fm {
      line = $0
      sub(/\r$/, "", line)
      if (in_list) {
        if (line ~ /^[[:space:]]+-/) next
        in_list = 0
      }
      if (line ~ /^(slug|session_date|session_id):/) next
      if (line ~ /^sessions:[[:space:]]*$/) { in_list = 1; next }
      if (ENVIRON["FM_SRC"] != "" && line ~ /^sources:[[:space:]]*$/) { in_list = 1; next }
      print line
      if (line ~ /^title:/) emit()
    }
  ' "$1"
}

# frontmatter より後の本文。
retro_body() { # <retro>
  awk '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { fm = 0; next }
    fm { next }
    { sub(/\r$/, ""); print }
  ' "$1"
}

# 古い順の RETRO を、節（## 見出し）ごとに本文を連結して1本にする。
# 先頭のファイルはそのまま。後ろのファイルは、テンプレートのコメント行と空の
# 箇条書きを落とし、決定の番号を先頭の最大番号の次から振り直す。振り直した番号は、
# 同じファイルの「決定と理由」の中の参照（D-###）にも反映する。雛形のままの決定
# （タイトルが <決定の一行> で、背景・決定・理由・影響がすべて空）は持ち込まない。
# 後ろの「対象セッション」は、そのセッションの開始日を追記の行として残す。
# 後ろのファイルの節の外の本文（# RETRO: の行を除く）は、先頭の節の外の本文の後ろに残す。
# 節の無いファイルも、本文を落とさない。
# コードフェンス（``` / ~~~）の中は見出しとして扱わず、行も落とさない。
# フェンスは開きの記号と数を覚え、同じ記号で数が開き以上の、後ろが空白だけの行で閉じる。
merge_bodies() { # <retro>...
  awk '
    function trim(s) {
      sub(/^\n+/, "", s)
      sub(/\n+$/, "", s)
      return s
    }
    # 決定の参照 D-<番号> を、対応表 dmap にある番号だけ同時に置き換える。
    function remap(s,    out, pre, tok, n, c) {
      out = ""
      while (match(s, /D-[0-9]+/)) {
        pre = substr(s, 1, RSTART - 1)
        tok = substr(s, RSTART, RLENGTH)
        s = substr(s, RSTART + RLENGTH)
        c = (pre == "" ? "" : substr(pre, length(pre), 1))
        n = substr(tok, 3) + 0
        if (c !~ /[A-Za-z0-9_]/ && (n in dmap)) tok = sprintf("D-%03d", dmap[n])
        out = out pre tok
      }
      return out s
    }
    function is_template_block(j, key, a, b,    k, l) {
      if (L[j, key, a] !~ /^### D-[0-9]+[[:space:]]+<決定の一行>[[:space:]]*$/) return 0
      for (k = a + 1; k <= b; k++) {
        l = L[j, key, k]
        if (l ~ /^[[:space:]]*$/) continue
        if (!F[j, key, k] && l ~ /^- (背景|決定|理由|影響):[[:space:]]*$/) continue
        return 0
      }
      return 1
    }
    function decisions(j, key,    m, k, e, keep, num, out, l) {
      m = N[j, key]
      for (k in dmap) delete dmap[k]
      for (k in newhead) delete newhead[k]
      for (k = 1; k <= m; k++) keep[k] = 1
      for (k = 1; k <= m; k++) {
        if (F[j, key, k] || L[j, key, k] !~ /^### D-[0-9]+/) continue
        for (e = k + 1; e <= m; e++) if (!F[j, key, e] && L[j, key, e] ~ /^### /) break
        if (is_template_block(j, key, k, e - 1)) {
          for (; k < e; k++) keep[k] = 0
          k--
          continue
        }
        num = L[j, key, k]
        sub(/^### D-/, "", num)
        sub(/[^0-9].*$/, "", num)
        maxd++
        dmap[num + 0] = maxd
        newhead[k] = maxd
      }
      out = ""
      for (k = 1; k <= m; k++) {
        if (!keep[k]) continue
        l = L[j, key, k]
        if (!F[j, key, k]) {
          if (k in newhead) {
            sub(/^### D-[0-9]+/, "", l)
            l = sprintf("### D-%03d", newhead[k]) remap(l)
            delete newhead[k]
          } else {
            l = remap(l)
          }
        }
        out = out l "\n"
      }
      return out
    }
    function joined(j, key,    m, k, out) {
      m = N[j, key]
      out = ""
      for (k = 1; k <= m; k++) out = out L[j, key, k] "\n"
      return out
    }
    FNR == 1 {
      f++
      cur = ""
      fence = ""
      infm = ($0 ~ /^---\r?$/)
      if (infm) next
    }
    infm { if ($0 ~ /^---\r?$/) infm = 0; next }
    {
      line = $0
      sub(/\r$/, "", line)
      fenced = 0
      if (fence != "") {
        fenced = 1
        # 閉じは開きと同じ記号で、数が開き以上、後ろは空白だけの行。
        if (match(line, /^[[:space:]]*(`+|~+)[[:space:]]*$/)) {
          run = line
          gsub(/[[:space:]]/, "", run)
          if (substr(run, 1, 1) == substr(fence, 1, 1) && length(run) >= length(fence)) fence = ""
        }
      } else if (match(line, /^[[:space:]]*(```+|~~~+)/)) {
        fenced = 1
        fence = substr(line, RSTART, RLENGTH)
        gsub(/[[:space:]]/, "", fence)
      }
      if (!fenced && line ~ /^## /) {
        cur = substr(line, 4)
        if (!(cur in seen)) { seen[cur] = 1; order[++no] = cur }
        next
      }
      if (f > 1 && !fenced) {
        if (line ~ /^[[:space:]]*<!--.*-->[[:space:]]*$/) next
        if (line ~ /^-[[:space:]]*$/) next
        if (cur == "" && line ~ /^# RETRO:/) next
        if (cur == "対象セッション") {
          if (line ~ /^- slug:/) next
          if (line ~ /^- セッション開始日:/) {
            sub(/^- セッション開始日:[[:space:]]*/, "", line)
            line = "- 追記したセッションの開始日: " line
          }
        }
      }
      if (cur == "") {
        if (f == 1) pre = pre line "\n"
        else extra[f] = extra[f] line "\n"
        next
      }
      if (f == 1 && !fenced && cur == "決定と理由" && line ~ /^### D-[0-9]+/) {
        num = line
        sub(/^### D-/, "", num)
        sub(/[^0-9].*$/, "", num)
        if (num + 0 > maxd) maxd = num + 0
      }
      n = ++N[f, cur]
      L[f, cur, n] = line
      F[f, cur, n] = fenced
    }
    END {
      out = trim(pre)
      for (j = 2; j <= f; j++) {
        chunk = trim(extra[j])
        if (chunk == "") continue
        out = (out == "" ? chunk : out "\n\n" chunk)
      }
      if (out != "") printf "%s\n\n", out
      for (i = 1; i <= no; i++) {
        key = order[i]
        printf "## %s\n", key
        printed = 0
        for (j = 1; j <= f; j++) {
          if (j > 1 && key == "決定と理由") chunk = trim(decisions(j, key))
          else chunk = trim(joined(j, key))
          if (chunk == "") continue
          if (j > 1 && key == "対象セッション" && printed) printf "%s\n", chunk
          else printf "\n%s\n", chunk
          printed = 1
        }
        if (i < no) printf "\n"
      }
    }
  ' "$@"
}

# 「対象セッション」の末尾に、追記したセッションの開始日を足す。
append_session_line() { # <retro> <start date>
  APPEND_LINE="- 追記したセッションの開始日: $2" awk '
    function flush() {
      sub(/\n+$/, "", buf)
      printf "%s\n%s\n\n", buf, ENVIRON["APPEND_LINE"]
      buf = ""
      added = 1
    }
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { fm = 0; next }
    fm { next }
    {
      line = $0
      sub(/\r$/, "", line)
      if (in_target && line ~ /^## /) { flush(); in_target = 0 }
      if (in_target) { buf = buf line "\n"; next }
      if (line == "## 対象セッション" && !added) { in_target = 1; buf = line "\n"; next }
      print line
    }
    END {
      if (in_target) flush()
      if (!added) printf "\n## 対象セッション\n\n%s\n", ENVIRON["APPEND_LINE"]
    }
  ' "$1"
}

# 一時ファイルに書いてから置き換える（mode 600）。
install_retro() { # <tmp> <dest>
  chmod 600 "$1"
  mv -f -- "$1" "$2"
}

# 同じ slug の RETRO（ファイル名の slug が完全一致）。ファイル名順 = 日付の古い順。
slug_retros=""
if [[ -d "$retro_dir" ]]; then
  shopt -s nullglob
  for cand in "$retro_dir"/*-RETRO.md; do
    b="${cand##*/}"
    [[ "$b" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-RETRO\.md$ ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
    if [[ -L "$cand" ]]; then
      echo "new-retro-file: refusing symlink: $cand" >&2
      exit 1
    fi
    [[ -f "$cand" ]] || continue
    slug_retros="$slug_retros$cand"$'\n'
  done
  shopt -u nullglob
fi
slug_retros="$(printf '%s' "$slug_retros" | sed '/^$/d' | LC_ALL=C sort)"

# 日付違いで分かれた同 slug の RETRO は、最古の1本へ統合して他を消す。
if [[ -n "$slug_retros" && "$(printf '%s\n' "$slug_retros" | wc -l | tr -d ' ')" -gt 1 ]]; then
  into="$(printf '%s\n' "$slug_retros" | sed -n '1p')"
  merged_ids=""
  merged_sources=""
  merged_date=""
  merged_id=""
  while IFS= read -r part; do
    [[ -n "$part" ]] || continue
    part_date="$(retro_date_of "$part")"
    part_ids="$(retro_recorded_ids "$part")"
    while IFS= read -r one; do
      [[ -n "$one" ]] || continue
      if ! printf '%s' "$merged_ids" | grep -qxF -- "$one"; then
        merged_ids="$merged_ids$one"$'\n'
      fi
    done <<<"$part_ids"
    # 旧 RETRO の sources は和集合で残す。統合後も元のセッションを sources の交差で判定するため。
    while IFS= read -r one; do
      [[ -n "$one" ]] || continue
      if ! printf '%s' "$merged_sources" | grep -qxF -- "$one"; then
        merged_sources="$merged_sources$one"$'\n'
      fi
    done <<<"$(retro_frontmatter_field "$part" sources)"
    if [[ -z "$merged_date" || "$part_date" < "$merged_date" ]]; then
      merged_date="$part_date"
      merged_id="$(retro_frontmatter_field "$part" session_id | sed -n '1p')"
      [[ -n "$merged_id" ]] || merged_id="$(printf '%s\n' "$part_ids" | sed -n '1p')"
    fi
  done <<<"$slug_retros"
  parts=()
  while IFS= read -r part; do
    [[ -n "$part" ]] && parts+=("$part")
  done <<<"$slug_retros"
  tmp="$(mktemp "$retro_dir/.merge.XXXXXX")"
  {
    rewrite_frontmatter "$into" "$merged_date" "$merged_id" "$merged_ids" "$merged_sources"
    printf '\n'
    merge_bodies "${parts[@]}"
  } >"$tmp"
  install_retro "$tmp" "$into"
  for part in "${parts[@]}"; do
    [[ "$part" != "$into" ]] || continue
    rm -f -- "$part"
    printf 'merge: %s -> %s\n' "$part" "$into" >&2
  done
  slug_retros="$into"
fi

existing_retro=""
if [[ -n "$slug_retros" ]]; then
  if retro_has_session "$slug_retros"; then
    existing_retro="$slug_retros"
    # RETRO の作成後に足された後日の SPEC / REVIEW は、後続セッションとして追記する。
    # 上限 B は RETRO の date と、記録済みの開始日の最大。--force では追記しない。
    if ((force == 0)); then
      bound=""
      rd="$(retro_frontmatter_field "$existing_retro" date | sed -n '1p')"
      [[ "$rd" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && bound="$rd"
      while IFS= read -r one; do
        [[ -n "$one" ]] || continue
        session_id_parts "$one" || continue
        if [[ -z "$bound" || "$id_date" > "$bound" ]]; then bound="$id_date"; fi
      done <<<"$(retro_recorded_ids "$existing_retro")"
      later_date=""
      later_seq=""
      later_count=0
      while IFS=$'\t' read -r d n kind path; do
        [[ -n "$d" ]] || continue
        [[ -n "$bound" && "$d" > "$bound" ]] || continue
        later_count=$((later_count + 1))
        [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || continue
        if [[ -z "$later_date" || "$d" < "$later_date" ]]; then
          later_date="$d"
          later_seq="$n"
        elif [[ "$d" == "$later_date" ]] && ((n < later_seq)); then
          later_seq="$n"
        fi
      done <<<"$catalog"
      if [[ -n "$later_date" ]]; then
        new_ids="$(retro_recorded_ids "$existing_retro")"$'\n'"$slug/$later_date/$later_seq"
        new_id="$(retro_frontmatter_field "$existing_retro" session_id | sed -n '1p')"
        [[ -n "$new_id" ]] || new_id="$(printf '%s\n' "$new_ids" | sed -n '1p')"
        new_date="$(retro_date_of "$existing_retro")"
        tmp="$(mktemp "$retro_dir/.append.XXXXXX")"
        {
          rewrite_frontmatter "$existing_retro" "$new_date" "$new_id" "$new_ids"
          printf '\n'
          append_session_line "$existing_retro" "$later_date" | sed -e '1{/^$/d;}'
        } >"$tmp"
        install_retro "$tmp" "$existing_retro"
        printf 'append: %s\n' "$existing_retro" >&2
        printf 'later-work: %s: %s file(s) dated after %s were added after the RETRO; distill only them\n' "$slug" "$later_count" "$bound" >&2
        printf 'next-decision: %s\n' "$(next_decision "$existing_retro")" >&2
        print_result appended "$existing_retro"
        exit 0
      fi
    fi
  else
    # 同じタイトルの後続セッション: 既存 RETRO に追記する（上書きしない）。
    # 名前と session_date は記録したセッションの最古の開始日にする。
    base_retro="$slug_retros"
    base_date="$(retro_date_of "$base_retro")"
    new_ids="$(retro_recorded_ids "$base_retro")"$'\n'"$session_id"
    new_id="$(retro_frontmatter_field "$base_retro" session_id | sed -n '1p')"
    [[ -n "$new_id" ]] || new_id="$(printf '%s\n' "$new_ids" | sed -n '1p')"
    new_date="$base_date"
    dest="$base_retro"
    if [[ "$first_date" < "$base_date" ]]; then
      new_date="$first_date"
      new_id="$session_id"
      dest="$retro_dir/$first_date-$slug-RETRO.md"
      if [[ "$dest" != "$base_retro" && ( -e "$dest" || -L "$dest" ) ]]; then
        echo "new-retro-file: refusing to overwrite: $dest" >&2
        exit 1
      fi
    fi
    tmp="$(mktemp "$retro_dir/.append.XXXXXX")"
    {
      rewrite_frontmatter "$base_retro" "$new_date" "$new_id" "$new_ids"
      printf '\n'
      append_session_line "$base_retro" "$first_date" | sed -e '1{/^$/d;}'
    } >"$tmp"
    install_retro "$tmp" "$dest"
    if [[ "$dest" != "$base_retro" ]]; then
      rm -f -- "$base_retro"
    fi
    printf 'append: %s\n' "$dest" >&2
    printf 'next-decision: %s\n' "$(next_decision "$dest")" >&2
    print_result appended "$dest"
    exit 0
  fi
fi

# 2セッション以上を記録した RETRO は、--force でも作り直さない（前のセッションの蒸留を失う）。
if [[ -n "$existing_retro" ]] && ((force == 1)); then
  if [[ "$(retro_frontmatter_field "$existing_retro" sessions | sed '/^$/d' | wc -l | tr -d ' ')" -gt 1 ]]; then
    printf 'refusing to overwrite a merged RETRO: %s\n' "$existing_retro" >&2
    exit 1
  fi
fi

if [[ -n "$existing_retro" ]]; then
  retro="$existing_retro"
  recorded_id="$(retro_frontmatter_field "$retro" session_id | sed -n '1p')"
  recorded_date="$(retro_frontmatter_field "$retro" session_date | sed -n '1p')"
  if [[ -n "$recorded_id" ]]; then
    session_id="$recorded_id"
    [[ -n "$recorded_date" ]] && session_date="$recorded_date"
  elif [[ -n "$recorded_date" ]]; then
    # 旧 RETRO は記録済みの日付を正にする。その日付の SPEC / REVIEW が無いときだけ、
    # 今回の最小 NNN と日付を組で使い、ID と session_date をずらさない。
    # 記録済み日付のファイルは、対象の日付に限らず同じ slug の catalog から探す。
    dated_seq=""
    while IFS=$'\t' read -r d n kind path; do
      [[ -n "$d" ]] || continue
      [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || {
        [[ "$ask_only" -eq 1 && "$kind" == "ASK" ]] || continue
      }
      [[ "$d" == "$recorded_date" ]] || continue
      if [[ -z "$dated_seq" ]] || ((n < dated_seq)); then
        dated_seq="$n"
      fi
    done <<<"$catalog"
    if [[ -n "$dated_seq" ]]; then
      session_id="$slug/$recorded_date/$dated_seq"
      session_date="$recorded_date"
    else
      session_date="$first_date"
    fi
  fi
fi

[[ -L "$retro" ]] && {
  echo "new-retro-file: refusing to overwrite a symlink: $retro" >&2
  exit 1
}

if [[ -e "$retro" ]]; then
  if [[ -z "$existing_retro" ]]; then
    echo "new-retro-file: refusing to overwrite: $retro" >&2
    exit 1
  fi
  if ((force == 0)); then
    printf 'skip (exists): %s\n' "$retro" >&2
    print_result skipped "$retro"
    exit 0
  fi
fi

if [[ ! -d "$retro_dir" ]]; then
  created=0
  if [[ ! -d "$retro_dir" ]]; then
    mkdir -p "$retro_dir"
    created=1
  fi
  [[ -L "$retro_dir" || ! -d "$retro_dir" ]] && {
    echo "new-retro-file: refusing symlink: $retro_dir" >&2
    exit 1
  }
  if [[ "$created" -eq 1 ]]; then
    chmod 700 "$retro_dir"
  fi
fi

frontmatter_title() { # <file>
  awk '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    fm && /^title:/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^title:[ \t]*/, "", line)
      print line
      exit
    }
  ' "$1" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g'
}

# title は session_id が指す開始ファイルから取る。無ければその開始日で title のある
# SPEC / REVIEW、それでも無ければこのセッションの中で title のある最初の SPEC / REVIEW。
# 探す範囲は同じ slug の catalog。別セッションの title は拾わない。無ければ slug。
title=""
sid_nnn="${session_id##*/}"
sid_rest="${session_id%/*}"
sid_date="${sid_rest##*/}"
exact_title=""
date_title=""
date_nnn=""
any_title=""
any_nnn=""
any_date=""
if [[ "$sid_nnn" =~ ^[0-9]+$ && "$sid_date" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]]; then
  sid_nnn=$((10#$sid_nnn))
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || {
      [[ "$ask_only" -eq 1 && "$kind" == "ASK" ]] || continue
    }
    t="$(frontmatter_title "$path")"
    if [[ "$d" == "$sid_date" && "$n" -eq "$sid_nnn" && -n "$t" ]]; then
      exact_title="$t"
    fi
    if [[ "$d" == "$sid_date" && -n "$t" ]]; then
      if [[ -z "$date_nnn" ]] || ((n < date_nnn)); then
        date_nnn="$n"
        date_title="$t"
      fi
    fi
    in_this=1
    if [[ "$in_this" -eq 1 && -n "$t" ]]; then
      if [[ -z "$any_nnn" ]] || ((n < any_nnn)) || { ((n == any_nnn)) && [[ "$d" < "$any_date" ]]; }; then
        any_nnn="$n"
        any_date="$d"
        any_title="$t"
      fi
    fi
  done <<<"$catalog"
fi
if [[ -n "$exact_title" ]]; then
  title="$exact_title"
elif [[ -n "$date_title" ]]; then
  title="$date_title"
elif [[ -n "$any_title" ]]; then
  title="$any_title"
else
  title="$slug"
fi

today="$(date +%Y-%m-%d)"

{
  printf -- '---\n'
  printf 'title: "%s"\n' "$(yaml_escape "$title")"
  printf 'slug: "%s"\n' "$(yaml_escape "$slug")"
  printf 'session_date: %s\n' "$session_date"
  printf 'date: %s\n' "$today"
  printf 'session_id: "%s"\n' "$(yaml_escape "$session_id")"
  printf 'sessions:\n  - "%s"\n' "$(yaml_escape "$session_id")"
  printf 'status: draft\n'
  printf -- '---\n\n'
  printf '# RETRO: %s\n\n' "$(printf '%s' "$title" | tr '\n\r\t' '   ')"
  printf '## 対象セッション\n\n'
  printf -- '- slug: %s\n' "$slug"
  printf -- '- セッション開始日: %s\n' "$session_date"
  printf '\n'
  printf '## 決定と理由\n\n'
  printf '<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->\n\n'
  printf '### D-001 <決定の一行>\n\n'
  printf -- '- 背景:\n'
  printf -- '- 決定:\n'
  printf -- '- 理由:\n'
  printf -- '- 影響:\n\n'
  printf '## 学び・教訓\n\n'
  printf -- '- \n\n'
  printf '## 再利用できるパターン\n\n'
  printf -- '- \n\n'
  printf '## 想定外だったこと\n\n'
  printf -- '- \n\n'
  printf '## 次回への申し送り\n\n'
  printf -- '- \n'
} >"$retro"

chmod 600 "$retro"
print_result created "$retro"
