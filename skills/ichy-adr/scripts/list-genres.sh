#!/usr/bin/env bash
# List genres under an ADR directory.
#
#   list-genres.sh --docs <dir>
#   list-genres.sh --docs <dir> --ids <slug>
#
# --ids lists the ADRs of one genre instead: one line per ADR, id, heading,
# and part (the part name of a split genre, - for a flat file), separated by
# tabs, sorted by the id number. A genre that does not exist exits 1.
#
# One line per genre: slug, title, layout (file or dir), separated by tabs.
# Byte-sorted by slug. A missing directory prints nothing and exits 0.
# Does not create the directory. A file and a directory for the same slug
# is an error. Symlinks are refused.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
List ADR genres.

  list-genres.sh --docs <dir>
  list-genres.sh --docs <dir> --ids <slug>

Prints: slug<TAB>title<TAB>file|dir
With --ids: ADR-NNN<TAB>heading<TAB>part (- for a flat file)
A missing directory prints nothing and exits 0.
EOF
}

docs=""
ids_of=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "list-genres: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --ids)
      [[ $# -ge 2 && -n "$2" ]] || { echo "list-genres: --ids needs a value" >&2; exit 2; }
      ids_of="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "list-genres: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" ]] || { usage; exit 2; }
docs="$(adr_require_path list-genres "$docs")" || exit 1
if [[ ! -e "$docs" ]]; then
  if [[ -n "$ids_of" ]]; then
    echo "list-genres: no such genre: $ids_of" >&2
    exit 1
  fi
  exit 0
fi
if [[ ! -d "$docs" ]]; then
  echo "list-genres: not a directory: $docs" >&2
  exit 1
fi

if [[ -n "$ids_of" ]]; then
  valid_segment "$ids_of" || { echo "list-genres: bad genre: $ids_of" >&2; exit 2; }
  flat="$docs/$ids_of.md"
  dirp="$docs/$ids_of"
  if [[ -L "$flat" || -L "$dirp" ]]; then
    echo "list-genres: refusing symlink: $ids_of" >&2
    exit 1
  fi
  if [[ -e "$flat" && -e "$dirp" ]]; then
    echo "list-genres: ambiguous genre path: $ids_of" >&2
    exit 1
  fi
  pairs=()
  if [[ -f "$flat" ]]; then
    pairs+=("-" "$flat")
  elif [[ -d "$dirp" ]]; then
    shopt -s nullglob
    for f in "$dirp"/*.md; do
      adr_require_regular_file list-genres "$f" || exit 1
      base="$(basename "$f")"
      is_index_basename "$base" && continue
      pairs+=("${base%.md}" "$f")
    done
    shopt -u nullglob
  else
    echo "list-genres: no such genre: $ids_of" >&2
    exit 1
  fi
  i=0
  while [[ $i -lt ${#pairs[@]} ]]; do
    awk -v part="${pairs[i]}" '
      /^[ \t]*(```|~~~)/ { fence = !fence; next }
      !fence && /^## ADR-[0-9]+([ \t]|$)/ {
        id = $2
        h = $0
        sub(/^## ADR-[0-9]+[ \t]*/, "", h)
        n = id
        sub(/^ADR-/, "", n)
        printf "%d\t%s\t%s\t%s\n", n + 0, id, h, part
      }
    ' "${pairs[i + 1]}"
    i=$((i + 2))
  done | LC_ALL=C sort -t "$(printf '\t')" -k1,1n | cut -f2-
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
out="$tmp/rows"
: >"$out"

shopt -s nullglob
for f in "$docs"/*.md; do
  adr_require_regular_file list-genres "$f" || exit 1
  base="$(basename "$f")"
  is_index_basename "$base" && continue
  slug="${base%.md}"
  if [[ -e "$docs/$slug" ]]; then
    echo "list-genres: ambiguous genre path: $slug" >&2
    exit 1
  fi
  title="$(front_genre "$f")"
  [[ -n "$title" ]] || title="$slug"
  printf '%s\t%s\tfile\n' "$slug" "$title" >>"$out"
done
for d in "$docs"/*/; do
  [[ -d "$d" ]] || continue
  slug="$(basename "$d")"
  if [[ -e "$docs/$slug.md" ]]; then
    echo "list-genres: ambiguous genre path: $slug" >&2
    exit 1
  fi
  if [[ -L "${d%/}" ]]; then
    echo "list-genres: refusing symlink: ${d%/}" >&2
    exit 1
  fi
  title=""
  first=""
  for f in "$d"*.md; do
    adr_require_regular_file list-genres "$f" || exit 1
    base="$(basename "$f")"
    is_index_basename "$base" && continue
    if [[ -z "$first" || "$base" < "$first" ]]; then
      first="$base"
      title="$(front_genre "$f")"
    fi
  done
  [[ -n "$title" ]] || title="$slug"
  printf '%s\t%s\tdir\n' "$slug" "$title" >>"$out"
done
shopt -u nullglob

if [[ -s "$out" ]]; then
  LC_ALL=C sort "$out"
fi
