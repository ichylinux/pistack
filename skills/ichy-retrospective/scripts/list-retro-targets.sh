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
# A session starts on a date that has a SPEC. A later date with only a REVIEW
# continues that session and does not get its own TARGET. A SPEC on another
# date is another session, one TARGET each, and each ASK follows only its own
# TARGET. TARGETs of one slug come oldest first; new-retro-file.sh keeps one
# RETRO per slug and appends each later session to it. A SPEC-only session, a session with a must-fix,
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
  # SPEC がある日付がセッションの開始。SPEC が無い日の REVIEW は直前の続きで、行を分けない。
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
  start_dates="$(printf '%s' "$start_dates" | sed '/^$/d' | sort -u)"
  ask_only=0
  if [[ -z "$spec_dates" && -z "$review_dates" ]]; then
    # SPEC / REVIEW が1件も無いセッションは、最古の ASK 日付を開始日にする。
    ask_only=1
    ask_dates=""
    while IFS=$'\t' read -r d n kind path; do
      [[ "$d" ]] || continue
      [[ "$kind" == "ASK" ]] || continue
      ask_dates="$ask_dates$d"$'\n'
    done <<<"$catalog"
    start_dates="$(printf '%s' "$ask_dates" | sed '/^$/d' | sort -u | head -n 1)"
  fi
  [[ -n "$start_dates" ]] || continue
  first_start="$(printf '%s\n' "$start_dates" | head -n 1)"
  while IFS= read -r session_start; do
    [[ -n "$session_start" ]] || continue
    next_start=""
    while IFS= read -r sd; do
      [[ -n "$sd" ]] || continue
      if [[ "$sd" > "$session_start" ]]; then
        next_start="$sd"
        break
      fi
    done <<<"$start_dates"
    has_review=0
    if [[ "$ask_only" -eq 1 ]]; then
      has_review=1
    fi
    target_file=""
    target_seq=""
    asks=""
    while IFS=$'\t' read -r d n kind path; do
      [[ -n "$d" ]] || continue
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
        if [[ "$in_session" -eq 1 ]]; then
          asks="$asks$path"$'\n'
          if [[ "$ask_only" -eq 1 && "$d" == "$session_start" ]]; then
            if [[ -z "$target_file" ]] || ((n < target_seq)); then
              target_file="$path"
              target_seq="$n"
            fi
          fi
        fi
        continue
      fi
      if [[ "$d" == "$session_start" ]]; then
        in_session=1
      elif [[ "$d" > "$session_start" ]] && { [[ -z "$next_start" ]] || [[ "$d" < "$next_start" ]]; }; then
        in_session=1
      fi
      [[ "$in_session" -eq 1 ]] || continue
      if [[ "$kind" == "REVIEW" ]]; then
        has_review=1
      fi
      if [[ "$d" == "$session_start" ]]; then
        if [[ -z "$target_file" ]] || ((n < target_seq)); then
          target_file="$path"
          target_seq="$n"
        fi
      fi
    done <<<"$catalog"
    # SPEC だけのセッションは出さない。続きの REVIEW がある開始日は1行だけ出す。
    [[ "$has_review" -eq 1 && -n "$target_file" ]] || continue
    printf 'TARGET\t%s\t%s\n' "$slug" "$target_file"
    while IFS= read -r ask; do
      [[ -n "$ask" ]] || continue
      printf 'ASK\t%s\t%s\n' "$slug" "$ask"
    done <<<"$asks"
  done <<<"$start_dates"
done <<<"$slug_list"
shopt -u nullglob
