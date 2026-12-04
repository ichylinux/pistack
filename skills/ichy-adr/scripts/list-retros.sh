#!/usr/bin/env bash
# List RETRO files under a retrospecives directory.
#
#   list-retros.sh [--dir <dir>]
#
# Default directory: <cwd>/.pistack/retrospecives
# Prints absolute paths, one per line, byte-sorted. Names match
# YYYY-MM-DD-<slug>-RETRO.md. Does not create the directory.
# A missing directory prints nothing and exits 0.
# A symlink directory, or a symlink whose name matches, exits 1.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
List RETRO files and print absolute paths.

  list-retros.sh [--dir <dir>]

Default directory: <cwd>/.pistack/retrospecives
A missing directory prints nothing and exits 0. Symlinks are refused.
EOF
}

dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      [[ $# -ge 2 ]] || { echo "list-retros: --dir needs a value" >&2; exit 2; }
      dir="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "list-retros: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

if [[ -z "$dir" ]]; then
  dir=".pistack/retrospecives"
fi

dir="$(adr_require_path list-retros "$dir")" || exit 1
if [[ ! -e "$dir" ]]; then
  exit 0
fi
if [[ ! -d "$dir" ]]; then
  echo "list-retros: not a directory: $dir" >&2
  exit 1
fi

dir_abs="$(cd "$dir" && pwd)"
found=""
shopt -s nullglob
for f in "$dir_abs"/*-RETRO.md; do
  base="$(basename "$f")"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-.+-RETRO\.md$ ]] || continue
  if [[ -L "$f" ]]; then
    echo "list-retros: refusing symlink: $f" >&2
    exit 1
  fi
  [[ -f "$f" ]] || continue
  found="${found}${dir_abs}/${base}"$'\n'
done
shopt -u nullglob

if [[ -n "$found" ]]; then
  printf '%s' "$found" | LC_ALL=C sort
fi
