#!/usr/bin/env bash
# Create the RETRO record for one session and print its absolute path.
#
#   new-retro-file.sh <YYYY-MM-DD-<slug>-<NNN>-SPEC.md|...-REVIEW.md> [--force]
#
# Naming: <session-date>-<slug>-RETRO.md, where <session-date> is the start
# date of the target's session: the date of the SPEC that starts it, and the
# date of the lowest NNN SPEC or REVIEW on that date. An ASK is material and
# does not set the date, the title, or the NNN. A later REVIEW on a date with
# no SPEC continues that session and stays in the same file. A slug with no
# SPEC and no REVIEW (an ASK-only session) starts on its earliest ASK date,
# and the lowest NNN ASK on that date is its start file. A SPEC on another
# date starts another session and gets its own file. Adding a lower NNN on the
# same date keeps this RETRO while the recorded start SPEC or REVIEW is still
# present. One session = one RETRO.
# Location: the `retrospecives` directory next to the session directory
# (<cwd>/.pistack/sessions -> <cwd>/.pistack/retrospecives). The session
# directory must be a real `<...>/.pistack/sessions`, so the record can never be
# written outside a `.pistack/` namespace.
# The RETRO does not record session file paths or names. Cleanup deletes those
# files, and the record has to stay readable without them.
# An existing RETRO is kept as is and reported on stderr as
# `skip (exists): <path>`; --force overwrites it when it belongs to the same
# session. The RETRO records `session_id` `<slug>/<session date>/<lowest NNN
# SPEC or REVIEW>`, fixed by the first run. A different session that reuses the
# same slug on the same day is `skip (other session): <path>` and is never
# overwritten, not even by --force.
# The same session is an exact `session_id`, or a lower NNN on the same date
# while the recorded start SPEC or REVIEW is still present. A coexisting
# session with its own start date is not that case: its RETRO is a different
# file and is never overwritten. A RETRO without `session_id` (the old form)
# is matched by the intersection of its `sources`. New RETROs do not write
# `sources`. Once the recorded start file is gone, the remainder is another
# session: a stored file list would be the only way to tell it from a new
# session, and that list would point at files cleanup deletes.
# The next --force on an old RETRO writes `session_id` from the recorded
# session date and the lowest NNN SPEC or REVIEW on that date. That file is
# sought across the slug, not only on the target's date. When that date has no
# such file left, the identifier and the session date move together to the
# current lowest NNN. It does not write the file list back.
# The script never deletes session files.
# The script creates the retrospecives directory (mode 700 only when this
# process creates it) and the file (mode 600). It refuses symlinks.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create the RETRO record for one session and print its absolute path.

  new-retro-file.sh <session file> [--force]

  <session file>  YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md
                  (or -ASK.md when the slug has no SPEC and no REVIEW)
  --force         overwrite the existing RETRO of the same session
                  (another session's RETRO is skipped, and rejected even with --force)

Naming: <session-date>-<slug>-RETRO.md under the `retrospecives` directory next
to the session directory. <session-date> is the date of the SPEC that starts the
session, and the date of the lowest NNN SPEC or REVIEW on that date (an ASK
does not set the date, the title, or the NNN). A later REVIEW on a date with no
SPEC continues that session. A SPEC on another date is another session and gets
its own file. Adding a lower NNN on the same date keeps the same RETRO while the
recorded start SPEC or REVIEW is still present. The session file must live in
<...>/.pistack/sessions.

The RETRO does not record session file paths. A session is identified by
`session_id` (`<slug>/<session date>/<lowest NNN>`), recorded in the RETRO and
fixed by the first run. The same session is that id, or a lower NNN on the same
date while the recorded start SPEC or REVIEW is still present.
A RETRO without `session_id` (the old form) is matched by the intersection of its `sources`.
EOF
}

force=0
target=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --force)
      force=1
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

# セッション開始日は SPEC がある日付。その日の SPEC / REVIEW の最小 NNN が開始点。
# その日付に SPEC が無い、より後の REVIEW は直前のセッションの続き。
# 別の日付の SPEC は別セッションの開始。ASK は開始日・タイトル・NNN を決めない。
# 前のセッションが無い REVIEW だけの日付は、その日付自身が開始日。
spec_dates=""
review_dates=""
while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" ]] || continue
  case "$kind" in
    SPEC) spec_dates="$spec_dates$d"$'\n' ;;
    REVIEW) review_dates="$review_dates$d"$'\n' ;;
  esac
done <<<"$catalog"
spec_dates="$(printf '%s' "$spec_dates" | sed '/^$/d' | sort -u)"
review_dates="$(printf '%s' "$review_dates" | sed '/^$/d' | sort -u)"
start_dates="$spec_dates"
if [[ -n "$review_dates" ]]; then
  while IFS= read -r rd; do
    [[ -n "$rd" ]] || continue
    earlier_spec=""
    if [[ -n "$spec_dates" ]]; then
      earlier_spec="$(printf '%s\n' "$spec_dates" | awk -v d="$rd" '$0 <= d { print; exit }')"
    fi
    if [[ -z "$earlier_spec" ]]; then
      start_dates="$start_dates$rd"$'\n'
    fi
  done <<<"$review_dates"
fi
# SPEC / REVIEW が1件も無いセッションだけ、最古の ASK 日付を開始日にする。
ask_only=0
if [[ -z "$spec_dates" && -z "$review_dates" ]]; then
  ask_only=1
  ask_dates=""
  while IFS=$'\t' read -r d n kind path; do
    [[ "$d" ]] || continue
    [[ "$kind" == "ASK" ]] || continue
    ask_dates="$ask_dates$d"$'\n'
  done <<<"$catalog"
  start_dates="$(printf '%s' "$ask_dates" | sed '/^$/d' | sort -u | head -n 1)"
  if [[ "$target_kind" != "ASK" ]]; then
    echo "new-retro-file: no session file found for slug: $slug in $session_dir" >&2
    exit 1
  fi
fi
if [[ "$target_kind" == "ASK" && "$ask_only" -eq 0 ]]; then
  echo "new-retro-file: an ASK does not start a session when SPEC or REVIEW exists: $target" >&2
  exit 1
fi
start_dates="$(printf '%s' "$start_dates" | sed '/^$/d' | sort -u)"

session_start=""
while IFS= read -r sd; do
  [[ -n "$sd" ]] || continue
  if [[ "$sd" == "$target_date" || "$sd" < "$target_date" ]]; then
    session_start="$sd"
  fi
done <<<"$start_dates"
next_start=""
if [[ -n "$session_start" ]]; then
  while IFS= read -r sd; do
    [[ -n "$sd" ]] || continue
    if [[ "$sd" > "$session_start" ]]; then
      next_start="$sd"
      break
    fi
  done <<<"$start_dates"
fi
first_start=""
if [[ -n "$start_dates" ]]; then
  first_start="$(printf '%s\n' "$start_dates" | head -n 1)"
fi

first=""
first_seq=""
sources=""
while IFS=$'\t' read -r d n kind path; do
  [[ -n "$d" ]] || continue
  [[ -n "$session_start" ]] || continue
  in_session=0
  if [[ "$kind" == "ASK" ]]; then
    if [[ "$d" < "$session_start" ]]; then
      if [[ "$session_start" == "$first_start" ]]; then
        in_session=1
      fi
    elif [[ "$d" == "$session_start" ]]; then
      in_session=1
    elif [[ "$d" > "$session_start" ]] && { [[ -z "$next_start" ]] || [[ "$d" < "$next_start" ]]; }; then
      in_session=1
    fi
  elif [[ "$d" == "$session_start" ]]; then
    in_session=1
  elif [[ "$d" > "$session_start" ]] && { [[ -z "$next_start" ]] || [[ "$d" < "$next_start" ]]; }; then
    in_session=1
  fi
  [[ "$in_session" -eq 1 ]] || continue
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

# 既存 RETRO の frontmatter から sources（1行1パス）か単一フィールドを読む。
retro_frontmatter_field() { # <retro> <sources|field name>
  awk -v key="$2" '
    NR == 1 && /^---\r?$/ { fm = 1; next }
    fm && /^---\r?$/ { exit }
    !fm { next }
    key == "sources" && /^sources:[[:space:]]*$/ { in_sources = 1; next }
    key == "sources" && in_sources && /^[[:space:]]+-[[:space:]]*/ {
      line = $0
      sub(/\r$/, "", line)
      sub(/^[[:space:]]+-[[:space:]]*/, "", line)
      print line
      next
    }
    key == "sources" && in_sources { in_sources = 0 }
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

existing_retro=""
if [[ -d "$retro_dir" ]]; then
  shopt -s nullglob
  # 1) session_id の完全一致（開始点が同じセッション）を優先する。
  for cand in "$retro_dir"/*-"$slug"-RETRO.md; do
    [[ -f "$cand" ]] || continue
    cand_id="$(retro_frontmatter_field "$cand" session_id | sed -n '1p')"
    if [[ -n "$cand_id" && "$cand_id" == "$session_id" ]]; then
      existing_retro="$cand"
      break
    fi
  done
  # 2) 同じ開始日でより小さい NNN が後から足されたときは、記録済みの開始ファイルが
  #    残っている限り同じ RETRO。別開始日の同居セッションはこれに当たらない。
  #    旧 RETRO（session_id なし）だけ sources の交差で寄せる。
  if [[ -z "$existing_retro" ]]; then
    for cand in "$retro_dir"/*-"$slug"-RETRO.md; do
      [[ -f "$cand" ]] || continue
      cand_id="$(retro_frontmatter_field "$cand" session_id | sed -n '1p')"
      if [[ -n "$cand_id" ]]; then
        session_id_parts "$cand_id" || continue
        [[ "$id_date" == "$first_date" ]] || continue
        ((id_nnn > first_seq)) || continue
        start_file_present "$id_date" "$id_nnn" || continue
        existing_retro="$cand"
        break
      elif retro_sources_intersect "$cand"; then
        existing_retro="$cand"
        break
      fi
    done
  fi
  shopt -u nullglob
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
    if ((force == 1)); then
      printf 'refusing to overwrite another session: %s\n' "$retro" >&2
      exit 1
    fi
    printf 'skip (other session): %s\n' "$retro" >&2
    printf '%s\n' "$retro"
    exit 0
  fi
  if ((force == 0)); then
    printf 'skip (exists): %s\n' "$retro" >&2
    printf '%s\n' "$retro"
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
    in_this=0
    if [[ -n "$session_start" && "$d" == "$session_start" ]]; then
      in_this=1
    elif [[ -n "$session_start" && "$d" > "$session_start" ]] && { [[ -z "$next_start" ]] || [[ "$d" < "$next_start" ]]; }; then
      in_this=1
    fi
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
printf '%s\n' "$retro"
