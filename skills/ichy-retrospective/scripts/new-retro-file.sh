#!/usr/bin/env bash
# Create the RETRO record for one session and print its absolute path.
#
#   new-retro-file.sh <YYYY-MM-DD-<slug>-<NNN>-SPEC.md|...-REVIEW.md> [--force]
#
# Naming: <session-date>-<slug>-RETRO.md, where <session-date> is the date of
# the lowest NNN SPEC or REVIEW. An ASK is a source and does not set the date,
# the title, or the NNN. The date keeps the record 1:1 with the session even
# when a later session reuses the same slug. One session = one RETRO.
# Location: the `retrospecives` directory next to the session directory
# (<cwd>/.pistack/sessions -> <cwd>/.pistack/retrospecives). The session
# directory must be a real `<...>/.pistack/sessions`, so the record can never be
# written outside a `.pistack/` namespace.
# An existing RETRO is kept as is and reported on stderr as
# `skip (exists): <path>`; --force overwrites it when it belongs to the same
# session. The RETRO records the session identifier `<slug>/<session date>/
# <lowest NNN SPEC or REVIEW>`, so a different session that reuses the same slug
# on the same day is reported as `skip (other session): <path>` and is never
# overwritten, not even by --force. A RETRO without the identifier (the old
# form) is matched by the intersection of its `sources`. The next --force writes
# the identifier from the recorded session date and the lowest NNN SPEC or
# REVIEW on that date, or, when that date has no such file left, moves the
# identifier and the session date together to the current lowest NNN.
# The identifier depends only on the session's names, never on file contents,
# and it is fixed by the first run: editing a source file or adding one (even
# with a lower NNN) keeps the same RETRO and the same identifier. The RETRO is
# found by the recorded identifier, or else by the intersection of its `sources`
# with the session's files, so a later change of the lowest NNN does not create
# a second RETRO for the same session.
# The script never deletes session files.
# The script creates the retrospecives directory (mode 700 only when this
# process creates it) and the file (mode 600). It refuses symlinks.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create the RETRO record for one session and print its absolute path.

  new-retro-file.sh <session file> [--force]

  <session file>  YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md
  --force         overwrite the existing RETRO of the same session
                  (another session's RETRO is skipped, and rejected even with --force)

Naming: <session-date>-<slug>-RETRO.md under the `retrospecives` directory next
to the session directory. <session-date> is the date of the lowest NNN SPEC or
REVIEW of the first run (an ASK is a source and does not set the date, the
title, or the NNN); adding or removing a lower NNN keeps the same RETRO.
The session file must live in <...>/.pistack/sessions.

A session is identified by `session_id` (`<slug>/<session date>/<lowest NNN>`),
recorded in the RETRO and fixed by the first run. A RETRO without `session_id`
(the old form) is matched by the intersection of its `sources`.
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
[[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(SPEC|REVIEW)\.md$ ]] || {
  echo "new-retro-file: not a session name: $target (expected YYYY-MM-DD-<slug>-<NNN>-SPEC.md or -REVIEW.md)" >&2
  exit 1
}
slug="${BASH_REMATCH[1]}"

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

first=""
first_seq=""
first_date=""
sources=""
shopt -s nullglob
for f in "$session_dir"/*-SPEC.md "$session_dir"/*-REVIEW.md "$session_dir"/*-ASK.md; do
  b="${f##*/}"
  [[ "$b" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || continue
  [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
  n=$((10#${BASH_REMATCH[3]}))
  kind="${BASH_REMATCH[4]}"
  sources="$sources$f"$'\n'
  # 開始日・タイトル・session_id の NNN は SPEC / REVIEW だけ。ASK は sources に残す。
  [[ "$kind" == "ASK" ]] && continue
  if [[ -z "$first" ]] || ((n < first_seq)) ||
    { ((n == first_seq)) && [[ "${BASH_REMATCH[1]}" < "$first_date" ]]; }; then
    first="$f"
    first_seq="$n"
    first_date="${BASH_REMATCH[1]}"
  fi
done
shopt -u nullglob

[[ -n "$first" ]] || {
  echo "new-retro-file: no session file found for slug: $slug in $session_dir" >&2
  exit 1
}

# セッションのタイトルは SPEC / REVIEW の最小 NNN の frontmatter から取る（無ければ slug）。
title="$(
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
  ' "$first" | sed -e 's/^"//' -e 's/"$//' -e 's/\\"/"/g'
)"
[[ -n "$title" ]] || title="$slug"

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
# 既存 RETRO があればそちらの値を正とする（開始点が後から増減しても変わらない）。
session_id="$slug/$first_date/$first_seq"
session_date="$first_date"

[[ -L "$retro_dir" ]] && {
  echo "new-retro-file: refusing symlink: $retro_dir" >&2
  exit 1
}

# 既存 RETRO がこのセッションのものかを判定する。session_id が無い旧 RETRO は
# sources の交差で判定し、交差しなければ別セッションとして扱う。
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
  # 2) 最小 NNN が後から増減したセッションは、sources の交差で同じ RETRO に寄せる。
  if [[ -z "$existing_retro" ]]; then
    for cand in "$retro_dir"/*-"$slug"-RETRO.md; do
      [[ -f "$cand" ]] || continue
      if retro_sources_intersect "$cand"; then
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
    dated_seq=""
    while IFS= read -r source; do
      [[ -n "$source" ]] || continue
      source_base="${source##*/}"
      [[ "$source_base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-.+-([0-9]+)-(SPEC|REVIEW)\.md$ ]] || continue
      [[ "${BASH_REMATCH[1]}" == "$recorded_date" ]] || continue
      n=$((10#${BASH_REMATCH[2]}))
      if [[ -z "$dated_seq" ]] || ((n < dated_seq)); then
        dated_seq="$n"
      fi
    done <<<"$sources"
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

today="$(date +%Y-%m-%d)"

{
  printf -- '---\n'
  printf 'title: "%s"\n' "$(yaml_escape "$title")"
  printf 'slug: "%s"\n' "$(yaml_escape "$slug")"
  printf 'session_date: %s\n' "$session_date"
  printf 'date: %s\n' "$today"
  printf 'sources:\n'
  while IFS= read -r source; do
    [[ -n "$source" ]] || continue
    printf '  - "%s"\n' "$(yaml_escape "$source")"
  done <<<"$sources"
  printf 'session_id: "%s"\n' "$(yaml_escape "$session_id")"
  printf 'status: draft\n'
  printf -- '---\n\n'
  printf '# RETRO: %s\n\n' "$(printf '%s' "$title" | tr '\n\r\t' '   ')"
  printf '## 対象セッション\n\n'
  printf -- '- slug: %s\n' "$slug"
  printf -- '- セッション開始日: %s\n' "$session_date"
  printf -- '- ファイル:\n'
  while IFS= read -r source; do
    [[ -n "$source" ]] || continue
    printf '  - %s\n' "$source"
  done <<<"$sources"
  printf '\n'
  printf '## 決定と理由\n\n'
  printf '<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->\n\n'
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
