#!/usr/bin/env bash
# Delete a RETRO after it has been evaluated.
#
#   delete-retro.sh --docs <dir> [--skipped "D-002 D-005"] [--dropped "H-001"] <retro.md>
#   delete-retro.sh --docs <dir> [--dir <retros>]
#
# A path argument deletes that file only. Without one, each file listed by
# list-retros.sh is judged on its own. A file is deleted when parse-retro.sh
# returns one or more decision ids, the frontmatter slug is non-empty, and
# every id is accounted for: it appears as "- source: <slug> <id>" in a genre
# file, or it is listed in --skipped as a decision the caller judged unclear or
# local and therefore did not write. The index is not evidence. Split parts are.
# --skipped ids must exist in the file.
# Every handoff item (parse-handoff.sh) must be accounted for too: a task memo in
# <cwd>/.pistack/sessions carries it, or it is listed in --dropped as an item the
# caller judged not to be unfinished work. --dropped follows the rules of
# --skipped. Run it from the project root. The retrospecives directory is left in
# place. Removal is rm of the working-tree file.
# --docs is required. A path argument ignores --dir for selection. --skipped
# and --dropped need a path argument, because the ids differ per file.
# Exit 0 when the requested file was deleted, or when a pathless run listed
# nothing or deleted every listed file. Exit 1 when a file is kept or listing
# or the canonical directory cannot be checked. Exit 2 on usage errors.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
Delete a RETRO after it has been evaluated.

  delete-retro.sh --docs <dir> [--skipped "D-002 D-005"] [--dropped "H-001"] <retro.md>
  delete-retro.sh --docs <dir> [--dir <retros>]

A path deletes that file only. Every decision id must be covered by a
"- source: <slug> <id>" line in a genre file, or listed in --skipped as
judged unclear or local and left out of the canonical ADR. Every handoff item
must be in a task memo under <cwd>/.pistack/sessions, or listed in --dropped.
--skipped and --dropped need a path.
Prints "deleted: <path>" or "kept: <path>".
EOF
}

docs=""
dir=""
target=""
skipped=" "
dropped=" "

while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "delete-retro: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --skipped)
      [[ $# -ge 2 ]] || { echo "delete-retro: --skipped needs a value" >&2; exit 2; }
      for sk in $2; do
        [[ "$sk" =~ ^D-[0-9]+$ ]] || { echo "delete-retro: bad skipped id: $sk" >&2; exit 2; }
        skipped="${skipped}${sk} "
      done
      shift 2
      ;;
    --dropped)
      [[ $# -ge 2 ]] || { echo "delete-retro: --dropped needs a value" >&2; exit 2; }
      for dr in $2; do
        [[ "$dr" =~ ^H-[0-9]+$ ]] || { echo "delete-retro: bad dropped id: $dr" >&2; exit 2; }
        dropped="${dropped}${dr} "
      done
      shift 2
      ;;
    --dir)
      [[ $# -ge 2 ]] || { echo "delete-retro: --dir needs a value" >&2; exit 2; }
      dir="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        if [[ -n "$target" ]]; then
          echo "delete-retro: unknown argument: $1" >&2
          usage
          exit 2
        fi
        target="$1"
        shift
      done
      ;;
    -*)
      echo "delete-retro: unknown argument: $1" >&2
      usage
      exit 2
      ;;
    *)
      if [[ -n "$target" ]]; then
        echo "delete-retro: unknown argument: $1" >&2
        usage
        exit 2
      fi
      target="$1"
      shift
      ;;
  esac
done

[[ -n "$docs" ]] || { usage; exit 2; }
if [[ "$skipped" != " " && -z "$target" ]]; then
  echo "delete-retro: --skipped needs a retro path" >&2
  usage
  exit 2
fi

if [[ "$dropped" != " " && -z "$target" ]]; then
  echo "delete-retro: --dropped needs a retro path" >&2
  usage
  exit 2
fi

to_abs() {
  local p="$1"
  if [[ "$p" == /* ]]; then
    printf '%s\n' "$p"
  else
    printf '%s\n' "$(pwd)/$p"
  fi
}

append_sources() {
  awk '
    /^- source:/ {
      line = $0
      sub(/^- source:[[:space:]]*/, "", line)
      sub(/[[:space:]]+$/, "", line)
      if (line == "") next
      print line
      # One line may list several sources: "a D-001 b D-002". Emit each
      # "<slug> <id>" pair so every RETRO in a merged ADR is found.
      n = split(line, tok, /[[:space:]]+/)
      for (i = 2; i <= n; i++) {
        if (tok[i] ~ /^D-[0-9]+$/ && tok[i-1] !~ /^D-[0-9]+$/) {
          print tok[i-1] " " tok[i]
        }
      }
    }
  ' "$1" >>"$sources_file"
}

collect_sources() {
  local f d base
  shopt -s nullglob
  for f in "$docs"/*.md; do
    adr_require_regular_file delete-retro "$f" || return 1
    base="$(basename "$f")"
    is_index_basename "$base" && continue
    append_sources "$f"
  done
  for d in "$docs"/*/; do
    [[ -d "$d" ]] || continue
    if [[ -L "${d%/}" ]]; then
      echo "delete-retro: refusing symlink: ${d%/}" >&2
      return 1
    fi
    for f in "$d"*.md; do
      adr_require_regular_file delete-retro "$f" || return 1
      base="$(basename "$f")"
      is_index_basename "$base" && continue
      append_sources "$f"
    done
  done
  shopt -u nullglob
}

process_one() {
  local raw="$1" shown resolved parsed rc ids id slug missing sk items item_ids text
  shown="$(to_abs "$raw")"
  if ! resolved="$(adr_require_path delete-retro "$shown")"; then
    echo "kept: $shown"
    return 1
  fi
  if ! adr_require_regular_file delete-retro "$resolved"; then
    echo "kept: $resolved"
    return 1
  fi
  if [[ ! -f "$resolved" ]]; then
    echo "delete-retro: not a file: $resolved" >&2
    echo "kept: $resolved"
    return 1
  fi
  set +e
  parsed="$(bash "$parse" "$resolved" 2>"$err")"
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]]; then
    cat "$err" >&2
    echo "kept: $resolved"
    return 1
  fi
  ids="$(printf '%s\n' "$parsed" | awk '/^id: / { sub(/^id: /, ""); print }')"
  if [[ -z "$ids" ]]; then
    echo "delete-retro: no decisions: $resolved" >&2
    echo "kept: $resolved"
    return 1
  fi
  slug="$(front_slug "$resolved")"
  if [[ -z "$slug" ]]; then
    echo "delete-retro: no slug: $resolved" >&2
    echo "kept: $resolved"
    return 1
  fi
  for sk in $skipped; do
    if ! printf '%s\n' "$ids" | grep -qxF -- "$sk"; then
      echo "delete-retro: unknown skipped id: $sk" >&2
      echo "kept: $resolved"
      return 1
    fi
  done
  missing=0
  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    if grep -qxF -- "${slug} ${id}" "$sources_file"; then
      continue
    fi
    case "$skipped" in
      *" $id "*) continue ;;
    esac
    echo "delete-retro: source missing: ${slug} ${id}" >&2
    missing=1
  done <<<"$ids"
  if ! items="$(handoff_items delete-retro "$resolved")"; then
    echo "kept: $resolved"
    return 1
  fi
  item_ids="$(printf '%s\n' "$items" | cut -f 1)"
  for sk in $dropped; do
    if ! grep -qxF -- "$sk" <<<"$item_ids"; then
      echo "delete-retro: unknown dropped id: $sk" >&2
      echo "kept: $resolved"
      return 1
    fi
  done
  while IFS=$'\t' read -r id text; do
    [[ -z "$id" ]] && continue
    case "$dropped" in
      *" $id "*) continue ;;
    esac
    if ! handoff_find_memo "$(handoff_source_line "$resolved" "$id" "$text")" "$PWD/.pistack/sessions" >/dev/null; then
      echo "delete-retro: handoff item not settled: $id" >&2
      missing=1
    fi
  done <<<"$items"
  if [[ "$missing" -ne 0 ]]; then
    echo "kept: $resolved"
    return 1
  fi
  rm -f -- "$resolved"
  if [[ -e "$resolved" ]]; then
    echo "delete-retro: failed to delete: $resolved" >&2
    echo "kept: $resolved"
    return 1
  fi
  echo "deleted: $resolved"
  return 0
}

docs="$(adr_require_path delete-retro "$docs")" || exit 1
if [[ -e "$docs" ]]; then
  if [[ ! -d "$docs" ]]; then
    echo "delete-retro: not a directory: $docs" >&2
    exit 1
  fi
  bash "$script_dir/list-genres.sh" --docs "$docs" >/dev/null || exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
sources_file="$work/sources"
err="$work/err"
: >"$sources_file"
if [[ -d "$docs" ]]; then
  collect_sources || exit 1
fi

parse="$script_dir/parse-retro.sh"
list="$script_dir/list-retros.sh"

if [[ -n "$target" ]]; then
  if process_one "$target"; then
    exit 0
  fi
  exit 1
fi

if [[ -z "$dir" ]]; then
  dir=".pistack/retrospecives"
fi

set +e
listed="$(bash "$list" --dir "$dir" 2>"$err")"
rc=$?
set -e
if [[ "$rc" -ne 0 ]]; then
  cat "$err" >&2
  exit 1
fi
if [[ -z "$listed" ]]; then
  exit 0
fi

kept=0
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  if process_one "$f"; then
    :
  else
    kept=$((kept + 1))
  fi
done <<<"$listed"
if [[ "$kept" -ne 0 ]]; then
  exit 1
fi
exit 0
