#!/usr/bin/env bash
# List genres under an ADR directory.
#
#   list-genres.sh --docs <dir>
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

Prints: slug<TAB>title<TAB>file|dir
A missing directory prints nothing and exits 0.
EOF
}

docs=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "list-genres: --docs needs a value" >&2; exit 2; }
      docs="$2"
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
  exit 0
fi
if [[ ! -d "$docs" ]]; then
  echo "list-genres: not a directory: $docs" >&2
  exit 1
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
