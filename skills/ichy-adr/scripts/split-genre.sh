#!/usr/bin/env bash
# Turn one flat genre file into a directory of part files.
#
#   split-genre.sh --docs <dir> --genre <slug> --map <file>
#
# The map has one part per line: <part-slug> <ADR-id>...
# Blank lines and lines starting with # are ignored.
# Every ADR in the flat file must appear once. At least two parts are
# required, and each part needs one ADR. The script does not count lines
# or ADRs to decide whether to split. It splits only when invoked.
# The flat file is removed. The index is rebuilt.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
Split one genre file into a directory of parts.

  split-genre.sh --docs <dir> --genre <slug> --map <file>

The map lists every ADR once, across at least two parts.
Prints the absolute path of the genre directory.
EOF
}

docs=""
genre=""
map=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "split-genre: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --genre)
      [[ $# -ge 2 ]] || { echo "split-genre: --genre needs a value" >&2; exit 2; }
      genre="$2"
      shift 2
      ;;
    --map)
      [[ $# -ge 2 ]] || { echo "split-genre: --map needs a value" >&2; exit 2; }
      map="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "split-genre: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" && -n "$genre" && -n "$map" ]] || { usage; exit 2; }
valid_segment "$genre" || { echo "split-genre: bad genre: $genre" >&2; exit 2; }

docs="$(adr_require_path split-genre "$docs")" || exit 1
if [[ ! -d "$docs" ]]; then
  echo "split-genre: not a directory: $docs" >&2
  exit 1
fi
map="$(adr_require_path split-genre "$map")" || exit 1
if [[ ! -f "$map" ]]; then
  echo "split-genre: not a file: $map" >&2
  exit 1
fi

flat="$docs/$genre.md"
dirp="$docs/$genre"
if [[ -L "$flat" || -L "$dirp" ]]; then
  echo "split-genre: refusing symlink: $genre" >&2
  exit 1
fi
if [[ -d "$dirp" ]]; then
  echo "split-genre: genre is already split: $genre" >&2
  exit 1
fi
if [[ ! -f "$flat" ]]; then
  echo "split-genre: genre file not found: $genre" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/body" "$tmp/staged"
: >"$tmp/order"
: >"$tmp/assign"
: >"$tmp/part-order"

while IFS= read -r line || [[ -n "$line" ]]; do
  case "$line" in
    '' | \#*) continue ;;
  esac
  part="${line%% *}"
  rest="${line#"$part"}"
  rest="${rest# }"
  valid_segment "$part" || { echo "split-genre: bad part: $part" >&2; exit 2; }
  if grep -qxF -- "$part" "$tmp/part-order"; then
    echo "split-genre: duplicate part: $part" >&2
    exit 1
  fi
  printf '%s\n' "$part" >>"$tmp/part-order"
  if [[ -z "$rest" ]]; then
    echo "split-genre: empty part: $part" >&2
    exit 1
  fi
  rest_ids="$rest"
  while [[ -n "$rest_ids" ]]; do
    one="${rest_ids%% *}"
    if [[ "$rest_ids" == *" "* ]]; then
      rest_ids="${rest_ids#* }"
    else
      rest_ids=""
    fi
    [[ "$one" =~ ^ADR-[0-9]{3,}$ ]] || { echo "split-genre: bad adr id: $one" >&2; exit 1; }
    if awk -F '\t' -v id="$one" '$1 == id { found = 1 } END { exit(found ? 0 : 1) }' "$tmp/assign"; then
      echo "split-genre: duplicate adr: $one" >&2
      exit 1
    fi
    printf '%s\t%s\n' "$one" "$part" >>"$tmp/assign"
  done
done <"$map"

part_count="$(grep -c . "$tmp/part-order" || true)"
if [[ "$part_count" -lt 2 ]]; then
  echo "split-genre: need two parts" >&2
  exit 1
fi

current=""
while IFS= read -r line || [[ -n "$line" ]]; do
  if [[ "$line" == "## ADR-"* ]]; then
    rest="${line#\#\# }"
    id="${rest%% *}"
    if [[ "$id" =~ ^ADR-[0-9]{3,}$ ]]; then
      if [[ -e "$tmp/body/$id" ]]; then
        echo "split-genre: duplicate adr: $id" >&2
        exit 1
      fi
      current="$id"
      printf '%s\n' "$id" >>"$tmp/order"
      : >"$tmp/body/$id"
    fi
  fi
  if [[ -n "$current" ]]; then
    printf '%s\n' "$line" >>"$tmp/body/$current"
  fi
done <"$flat"

if [[ ! -s "$tmp/order" ]]; then
  echo "split-genre: no adr in genre: $genre" >&2
  exit 1
fi

while IFS= read -r id; do
  [[ -n "$id" ]] || continue
  if ! awk -F '\t' -v id="$id" '$1 == id { found = 1 } END { exit(found ? 0 : 1) }' "$tmp/assign"; then
    echo "split-genre: unassigned adr: $id" >&2
    exit 1
  fi
done <"$tmp/order"

while IFS="$(printf '\t')" read -r id part; do
  [[ -n "$id" ]] || continue
  if [[ ! -f "$tmp/body/$id" ]]; then
    echo "split-genre: unknown adr: $id" >&2
    exit 1
  fi
done <"$tmp/assign"

while IFS= read -r part; do
  [[ -n "$part" ]] || continue
  if ! awk -F '\t' -v p="$part" '$2 == p { found = 1 } END { exit(found ? 0 : 1) }' "$tmp/assign"; then
    echo "split-genre: empty part: $part" >&2
    exit 1
  fi
done <"$tmp/part-order"

display="$(front_genre "$flat")"
[[ -n "$display" ]] || display="$genre"

assigned_part() {
  awk -F '\t' -v id="$1" '$1 == id { print $2; exit }' "$tmp/assign"
}

while IFS= read -r part; do
  [[ -n "$part" ]] || continue
  {
    printf -- '---\n'
    printf 'genre: "%s"\n' "$(yaml_escape "$display")"
    printf 'slug: "%s"\n' "$(yaml_escape "$genre")"
    printf 'part: "%s"\n' "$(yaml_escape "$part")"
    printf -- '---\n\n'
    printf '# %s\n\n' "$display"
    while IFS= read -r id; do
      [[ -n "$id" ]] || continue
      [[ "$(assigned_part "$id")" == "$part" ]] || continue
      cat "$tmp/body/$id"
    done <"$tmp/order"
  } >"$tmp/staged/$part.md"
  chmod 644 "$tmp/staged/$part.md"
done <"$tmp/part-order"

dup_id="$(awk '
  /^## ADR-[0-9]+$/ || /^## ADR-[0-9]+ / {
    rest = substr($0, 4)
    id = rest
    sub(/ .*/, "", id)
    if (seen[id]) { print id; exit }
    seen[id] = 1
  }
' "$tmp/staged"/*.md)"
if [[ -n "$dup_id" ]]; then
  echo "split-genre: duplicate adr: $dup_id" >&2
  exit 1
fi

adr_refuse_indirect split-genre "$docs" || exit 1
bash "$script_dir/render-index.sh" --docs "$docs" --check >/dev/null

bak="$docs/.$genre.split-bak"
moved=0
cleanup_split() {
  if [[ "${moved:-0}" -eq 1 && -n "${bak:-}" && -f "$bak" ]]; then
    rm -rf "$dirp"
    mv "$bak" "$flat"
    moved=0
  fi
  rm -rf "$tmp"
}
trap cleanup_split EXIT

mv "$flat" "$bak"
moved=1
mkdir "$dirp"
chmod 755 "$dirp"
set +e
cp "$tmp/staged/"*.md "$dirp/"
rc=$?
set -e
if [[ "$rc" -ne 0 ]]; then
  echo "split-genre: copy failed" >&2
  exit 1
fi
chmod 644 "$dirp"/*.md
set +e
bash "$script_dir/render-index.sh" --docs "$docs" >/dev/null
rc=$?
set -e
if [[ "$rc" -ne 0 ]]; then
  exit "$rc"
fi
rm -f "$bak"
moved=0
dir_abs="$(cd "$dirp" && pwd)"
printf '%s\n' "$dir_abs"
