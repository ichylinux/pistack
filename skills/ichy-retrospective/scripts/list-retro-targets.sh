#!/usr/bin/env bash
# List the sessions ichy-retrospective distills by default: the sessions
# ichy-cleanup would DELETE, plus the ASK records that share their slug.
#
#   list-retro-targets.sh [dir|report.md|spec.md]
#
# stdout is TSV, one row per file:
#   TARGET  <slug>  <session file>   (the lowest NNN SPEC or REVIEW on the
#                                     session start date)
#   ASK     <slug>  <ask file>       (an ASK of that session, printed after its
#                                     TARGET; an ASK does not set the start date)
# One TARGET per slug. The session starts on the earliest date of the SPEC /
# REVIEW files that exist for the slug (an ASK-only slug starts on its earliest
# ASK date); every existing file belongs to that one session. The TARGET file is
# the lowest NNN on the start date, and every ASK of the slug follows it.
# new-retro-file.sh keeps one RETRO per slug and appends files added after the
# RETRO was written. A SPEC-only session, a session with a must-fix,
# a question, or a regression (fix 由来の回帰) still open, and a session with a newer unreviewed SPEC never appear.
# Open low and info findings do not keep a session out. The deletion rule lives
# in cleanup-reviews.sh; this script runs its dry run and reads the DELETE lines
# instead of re-implementing the decision. One KEEP reason is finished too:
# "no RETRO for this session" (the retrospective has not been saved yet, so
# cleanup keeps the session; distillation is what produces that RETRO).
# A SPEC / REVIEW kept for "ASK not done (status=...)" is a target as well: cleanup
# checks that reason only after the unresolved, spec-only, and pending-SPEC
# reasons, so the session is resolved and only its ASK keeps it from deletion.
# An ASK-only session whose ASK is not done never appears (its KEEP rows are ASK
# rows, not SPEC / REVIEW rows). status: ready (an interview waiting for
# implementation) is not done, so an ASK-only ready session never appears either.
# A session kept for "SPEC not implemented" (the newest SPEC is still ready or
# implementing) never
# appears, with or without a RETRO, whatever its ASK status.
# Git tracking is not a deletion condition, so it is not a KEEP reason.
# No argument, and .pistack / .pistack/ / ./.pistack, mean <cwd>/.pistack/sessions.
# The directory is not created.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cleanup="$script_dir/../../ichy-cleanup/scripts/cleanup-reviews.sh"
[[ -f "$cleanup" ]] || {
  echo "list-retro-targets: missing $cleanup" >&2
  exit 3
}

case "$#" in
  0) cleanup_out="$(bash "$cleanup")" ;;
  1) cleanup_out="$(bash "$cleanup" "$1")" ;;
  *)
    echo "usage: $(basename "$0") [dir|report.md|spec.md]" >&2
    exit 2
    ;;
esac

dir=""
slugs=""
while IFS= read -r line; do
  case "$line" in
    '# dir: '*)
      dir="${line#\# dir: }"
      dir="${dir% (dry-run)}"
      dir="${dir% (apply)}"
      ;;
    'DELETE ['*)
      base="${line##*/}"
      [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]] || continue
      slugs="$slugs${BASH_REMATCH[1]}"$'\n'
      ;;
    'KEEP   ['*'<- ASK not done (status='*')')
      base="${line##*/}"
      base="${base%%  <-*}"
      [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC)\.md$ ]] || continue
      slugs="$slugs${BASH_REMATCH[1]}"$'\n'
      ;;
    *'<- no RETRO for this session; run ichy-retrospective first')
      base="${line##*/}"
      base="${base%%  <-*}"
      [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(REVIEW|SPEC|ASK)\.md$ ]] || continue
      slugs="$slugs${BASH_REMATCH[1]}"$'\n'
      ;;
  esac
done <<<"$cleanup_out"

[[ -n "$dir" ]] || exit 0
[[ -d "$dir" ]] || {
  echo "list-retro-targets: not a directory: $dir" >&2
  exit 1
}
dir="$(cd "$dir" && pwd)"

slug_list="$(printf '%s' "$slugs" | sed '/^$/d' | sort -u)"
[[ -n "$slug_list" ]] || exit 0

shopt -s nullglob
while IFS= read -r slug; do
  [[ -n "$slug" ]] || continue
  catalog=""
  for f in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md; do
    base="${f##*/}"
    [[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-([0-9]+)-(SPEC|REVIEW|ASK)\.md$ ]] || continue
    [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
    catalog="$catalog${BASH_REMATCH[1]}"$'\t'"$((10#${BASH_REMATCH[3]}))"$'\t'"${BASH_REMATCH[4]}"$'\t'"$f"$'\n'
  done
  # 開始日は現存する SPEC / REVIEW の最古の日付（無ければ最古の ASK 日付）。slug 全体が1セッション。
  session_start=""
  ask_only=0
  has_review=0
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    [[ "$kind" == "SPEC" || "$kind" == "REVIEW" ]] || continue
    [[ "$kind" == "REVIEW" ]] && has_review=1
    if [[ -z "$session_start" || "$d" < "$session_start" ]]; then
      session_start="$d"
    fi
  done <<<"$catalog"
  if [[ -z "$session_start" ]]; then
    ask_only=1
    has_review=1
    while IFS=$'\t' read -r d n kind path; do
      [[ -n "$d" ]] || continue
      [[ "$kind" == "ASK" ]] || continue
      if [[ -z "$session_start" || "$d" < "$session_start" ]]; then
        session_start="$d"
      fi
    done <<<"$catalog"
  fi
  [[ -n "$session_start" ]] || continue
  target_file=""
  target_seq=""
  asks=""
  while IFS=$'\t' read -r d n kind path; do
    [[ -n "$d" ]] || continue
    if [[ "$kind" == "ASK" ]]; then
      asks="$asks$path"$'\n'
      if [[ "$ask_only" -eq 1 && "$d" == "$session_start" ]]; then
        if [[ -z "$target_file" ]] || ((n < target_seq)); then
          target_file="$path"
          target_seq="$n"
        fi
      fi
      continue
    fi
    if [[ "$d" == "$session_start" ]]; then
      if [[ -z "$target_file" ]] || ((n < target_seq)); then
        target_file="$path"
        target_seq="$n"
      fi
    fi
  done <<<"$catalog"
  # SPEC だけのセッションは出さない。
  [[ "$has_review" -eq 1 && -n "$target_file" ]] || continue
  printf 'TARGET\t%s\t%s\n' "$slug" "$target_file"
  while IFS= read -r ask; do
    [[ -n "$ask" ]] || continue
    printf 'ASK\t%s\t%s\n' "$slug" "$ask"
  done <<<"$asks"
done <<<"$slug_list"
shopt -u nullglob
