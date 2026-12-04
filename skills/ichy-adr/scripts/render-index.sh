#!/usr/bin/env bash
# Rebuild docs/adr/README.md from genre files.
#
#   render-index.sh --docs <dir> [--check]
#
# The directory must already exist. Flat genres are <dir>/<slug>.md.
# Split genres are <dir>/<slug>/<part>.md. A slug that is both a file and
# a directory is an error. README.md is the index and is not a genre.
# Row order is genre slug byte order, then ADR number.
# --check validates and prints nothing. It does not write the index.
# The same ADR id in one genre is an error. README.md is matched
# without regard to case.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
Rebuild the ADR index from genre files.

  render-index.sh --docs <dir> [--check]

--check validates without writing. Otherwise prints the absolute path
of <dir>/README.md.
EOF
}

docs=""
check_only=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "render-index: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --check)
      check_only=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "render-index: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" ]] || { usage; exit 2; }
docs="$(adr_require_path render-index "$docs")" || exit 1
if [[ ! -d "$docs" ]]; then
  echo "render-index: not a directory: $docs" >&2
  exit 1
fi

cell() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/|/\\|/g' -e 's/	/ /g'
}

append_rows() {
  awk -v slug="$1" -v path="$3" '
    function yunquote(s,    i, n, c, nxt, out) {
      if (substr(s, 1, 1) != "\"") return s
      sub(/^"/, "", s)
      sub(/"$/, "", s)
      n = length(s)
      out = ""
      i = 1
      while (i <= n) {
        c = substr(s, i, 1)
        if (c == "\\" && i < n) {
          nxt = substr(s, i + 1, 1)
          if (nxt == "\\" || nxt == "\"") {
            out = out nxt
            i += 2
            continue
          }
        }
        out = out c
        i++
      }
      return out
    }
    function flush() {
      if (id == "") return
      if (status == "") status = "accepted"
      num = id
      sub(/^ADR-/, "", num)
      num = num + 0
      if (genre == "") genre = slug
      gsub(/\t/, " ", genre)
      gsub(/\t/, " ", heading)
      gsub(/\t/, " ", status)
      printf "%s\t%d\t%s\t%s\t%s\t%s\t%s\n", slug, num, genre, id, heading, status, path
    }
    BEGIN { id = ""; genre = ""; status = ""; heading = ""; meta = 0 }
    NR == 1 && /^---$/ { fm = 1; next }
    fm && /^---$/ { fm = 0; next }
    fm && /^genre:/ {
      line = $0
      sub(/^genre:[[:space:]]*/, "", line)
      genre = yunquote(line)
      next
    }
    {
      if ($0 ~ /^## ADR-[0-9]+$/ || $0 ~ /^## ADR-[0-9]+ /) {
        flush()
        rest = substr($0, 4)
        id = rest
        sub(/ .*/, "", id)
        heading = ""
        if (length(rest) > length(id)) heading = substr(rest, length(id) + 2)
        status = ""
        meta = 1
        next
      }
      if (meta && $0 ~ /^### /) { meta = 0; next }
      if (meta && (index($0, "- 背景:") == 1 || index($0, "- 決定:") == 1 || index($0, "- 理由:") == 1 || index($0, "- 影響:") == 1)) {
        meta = 0
      }
      if (meta && status == "" && id != "" && index($0, "- status:") == 1) {
        line = $0
        sub(/^- status:[[:space:]]*/, "", line)
        status = line
      }
    }
    END { flush() }
  ' "$2"
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
rows="$tmp/rows"
: >"$rows"

shopt -s nullglob
for f in "$docs"/*.md; do
  adr_require_regular_file render-index "$f" || exit 1
  base="$(basename "$f")"
  is_index_basename "$base" && continue
  slug="${base%.md}"
  if [[ -e "$docs/$slug" ]]; then
    echo "render-index: ambiguous genre path: $slug" >&2
    exit 1
  fi
  append_rows "$slug" "$f" "$base" >>"$rows"
done
for d in "$docs"/*/; do
  [[ -d "$d" ]] || continue
  slug="$(basename "$d")"
  if [[ -e "$docs/$slug.md" ]]; then
    echo "render-index: ambiguous genre path: $slug" >&2
    exit 1
  fi
  if [[ -L "${d%/}" ]]; then
    echo "render-index: refusing symlink: ${d%/}" >&2
    exit 1
  fi
  for f in "$d"*.md; do
    adr_require_regular_file render-index "$f" || exit 1
    base="$(basename "$f")"
    is_index_basename "$base" && continue
    append_rows "$slug" "$f" "$slug/$base" >>"$rows"
  done
done
shopt -u nullglob

dup_id="$(awk -F '\t' '
  $1 != "" {
    key = $1 "\034" $4
    if (seen[key]) { print $4; exit }
    seen[key] = 1
  }
' "$rows")"
if [[ -n "$dup_id" ]]; then
  echo "render-index: duplicate adr: $dup_id" >&2
  exit 1
fi

if [[ "$check_only" -eq 1 ]]; then
  exit 0
fi
adr_refuse_indirect render-index "$docs" || exit 1

sorted="$tmp/sorted"
LC_ALL=C sort -t "$(printf '\t')" -k1,1 -k2,2n "$rows" >"$sorted"

{
  printf '%s\n' '# ADR 索引'
  printf '\n'
  printf '%s\n' 'ジャンルと ADR の一覧。状態と所在はこのディレクトリのファイルから作る。手で編集しない。'
  printf '\n'
  printf '%s\n' '| ジャンル | ADR | 見出し | 状態 | 所在 |'
  printf '%s\n' '| --- | --- | --- | --- | --- |'
  while IFS="$(printf '\t')" read -r slug num display id heading status path; do
    [[ -n "$slug" ]] || continue
    printf '| %s | %s | %s | %s | %s |\n' \
      "$(cell "$display")" "$(cell "$id")" "$(cell "$heading")" \
      "$(cell "$status")" "$(cell "$path")"
  done <"$sorted"
} >"$tmp/README.md"

adr_require_regular_file render-index "$docs/README.md" || exit 1
index_tmp="$(mktemp "$docs/.adr-index.XXXXXX")"
trap 'rm -rf "$tmp"; [[ -n "${index_tmp:-}" ]] && rm -f "$index_tmp"' EXIT
cat "$tmp/README.md" >"$index_tmp"
mv "$index_tmp" "$docs/README.md"
index_tmp=""
if [[ -f "$docs/README.md" && ! -L "$docs/README.md" ]]; then
  chmod 644 "$docs/README.md"
fi
docs_abs="$(cd "$docs" && pwd)"
printf '%s\n' "$docs_abs/README.md"
