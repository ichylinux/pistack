#!/usr/bin/env bash
# Rebuild .pistack/adr/README.md from genre files.
#
#   render-index.sh --docs <dir> [--check] [--labels ja|en] [--root <dir>]
#
# The directory must already exist. Flat genres are <dir>/<slug>.md.
# Split genres are <dir>/<slug>/<part>.md. A slug that is both a file and
# a directory is an error. README.md is the index and is not a genre.
# Row order is genre slug byte order, then ADR number.
# --check validates and prints nothing. It does not write the index.
# The same ADR id in one genre is an error. README.md is matched
# without regard to case.
# The ADR column is a Markdown link to that heading's GitHub anchor.
# The location column stays a relative path. Column order is unchanged.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"
# shellcheck disable=SC1090
. "$script_dir/translation-lib.sh"

usage() {
  cat >&2 <<'EOF'
Rebuild the ADR index from genre files.

  render-index.sh --docs <dir> [--check] [--labels ja|en] [--root <dir>]

--check validates without writing. Otherwise prints the absolute path
of <dir>/README.md. --labels chooses the index chrome. The default is ja.
When <root>/.pistack/config names a translation directory and <dir> is
<root>/.pistack/adr, that directory is not indexed and the index links to
its README. Rendering the translation directory itself uses English
chrome unless --labels is set.
EOF
}

docs=""
check_only=0
labels="ja"
labels_set=0
root_arg=""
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
    --labels)
      [[ $# -ge 2 ]] || { echo "render-index: --labels needs a value" >&2; exit 2; }
      labels="$2"
      labels_set=1
      shift 2
      ;;
    --root)
      [[ $# -ge 2 ]] || { echo "render-index: --root needs a value" >&2; exit 2; }
      root_arg="$2"
      shift 2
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
case "$labels" in
  ja | en) ;;
  *)
    echo "render-index: invalid labels: $labels" >&2
    exit 2
    ;;
esac
docs="$(adr_require_path render-index "$docs")" || exit 1
if [[ ! -d "$docs" ]]; then
  echo "render-index: not a directory: $docs" >&2
  exit 1
fi
set +e
translation_load render-index "$docs" "$root_arg"
load_rc=$?
set -e
if [[ "$load_rc" -ne 0 ]]; then
  exit "$load_rc"
fi
if [[ "$labels_set" -eq 0 && "$tr_auto_en" -eq 1 ]]; then
  labels="en"
fi

cell() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/|/\\|/g' -e 's/	/ /g'
}

# LC_ALL=C keeps awk byte-oriented so the slug walk matches on bash 3.2 awk.
append_rows() {
  LC_ALL=C awk -v slug="$1" -v path="$3" '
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
    function ord(c) { return _ord[c] }
    function next_cp(s, i,    n, b1, b2, b3, b4) {
      slug_adv = 0
      n = length(s)
      if (i > n) return -1
      b1 = ord(substr(s, i, 1))
      if (b1 < 128) { slug_adv = 1; return b1 }
      if (b1 >= 194 && b1 <= 223 && i + 1 <= n) {
        b2 = ord(substr(s, i + 1, 1))
        if (b2 >= 128 && b2 <= 191) {
          slug_adv = 2
          return (b1 - 192) * 64 + (b2 - 128)
        }
      }
      if (b1 >= 224 && b1 <= 239 && i + 2 <= n) {
        b2 = ord(substr(s, i + 1, 1))
        b3 = ord(substr(s, i + 2, 1))
        if (b2 >= 128 && b2 <= 191 && b3 >= 128 && b3 <= 191) {
          slug_adv = 3
          return (b1 - 224) * 4096 + (b2 - 128) * 64 + (b3 - 128)
        }
      }
      if (b1 >= 240 && b1 <= 244 && i + 3 <= n) {
        b2 = ord(substr(s, i + 1, 1))
        b3 = ord(substr(s, i + 2, 1))
        b4 = ord(substr(s, i + 3, 1))
        if (b2 >= 128 && b2 <= 191 && b3 >= 128 && b3 <= 191 && b4 >= 128 && b4 <= 191) {
          slug_adv = 4
          return (b1 - 240) * 262144 + (b2 - 128) * 4096 + (b3 - 128) * 64 + (b4 - 128)
        }
      }
      slug_adv = 1
      return b1
    }
    function cp_utf8(cp,    b1, b2, b3) {
      if (cp < 128) return sprintf("%c", cp)
      if (cp < 2048) return sprintf("%c%c", int(cp / 64) + 192, (cp % 64) + 128)
      if (cp < 65536) {
        b1 = int(cp / 4096) + 224
        b2 = int((cp % 4096) / 64) + 128
        b3 = (cp % 64) + 128
        return sprintf("%c%c%c", b1, b2, b3)
      }
      return sprintf("%c%c%c%c", int(cp / 262144) + 240, int((cp % 262144) / 4096) + 128, int((cp % 4096) / 64) + 128, (cp % 64) + 128)
    }
    function is_js_space(cp) {
      if (cp == 9 || cp == 10 || cp == 11 || cp == 12 || cp == 13 || cp == 32) return 1
      if (cp == 160 || cp == 5760 || cp == 12288 || cp == 65279) return 1
      if (cp >= 8192 && cp <= 8202) return 1
      if (cp == 8232 || cp == 8233 || cp == 8239 || cp == 8287) return 1
      return 0
    }
    function is_github_punct(cp) {
      if (cp >= 33 && cp <= 47 && cp != 45) return 1
      if (cp >= 58 && cp <= 64) return 1
      if (cp >= 91 && cp <= 96 && cp != 95) return 1
      if (cp >= 123 && cp <= 126) return 1
      if (cp >= 8192 && cp <= 8303) return 1
      if (cp >= 11776 && cp <= 11903) return 1
      return 0
    }
    function github_slug(text,    n, i, cp, a, b, k, out, cps, nc) {
      split("", cps)
      nc = 0
      i = 1
      n = length(text)
      while (i <= n) {
        cp = next_cp(text, i)
        if (slug_adv < 1) break
        i += slug_adv
        if (cp >= 65 && cp <= 90) cp += 32
        nc++
        cps[nc] = cp
      }
      a = 1
      b = nc
      while (a <= b && is_js_space(cps[a])) a++
      while (b >= a && is_js_space(cps[b])) b--
      out = ""
      for (k = a; k <= b; k++) {
        cp = cps[k]
        if (is_github_punct(cp)) continue
        if (is_js_space(cp)) out = out "-"
        else out = out cp_utf8(cp)
      }
      return out
    }
    function assign_slug(text,    s, orig) {
      s = github_slug(text)
      orig = s
      while (s in slug_seen) {
        slug_seen[orig]++
        s = orig "-" (slug_seen[orig] + 0)
      }
      slug_seen[s] = 0
      return s
    }
    function is_atx(line,    s) {
      s = atx_line(line)
      if (line ~ /^ {4}/) return 0
      if (s ~ /^#{1,6}$/) return 1
      if (s ~ /^#{1,6}[ \t]/) return 1
      return 0
    }
    function atx_line(line,    s) {
      s = line
      sub(/^ {0,3}/, "", s)
      return s
    }
    function atx_text(line,    s, n) {
      s = line
      sub(/^ {0,3}/, "", s)
      n = 0
      while (n < length(s) && substr(s, n + 1, 1) == "#") n++
      s = substr(s, n + 1)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+#+[ \t]*$/, "", s)
      sub(/[ \t]+$/, "", s)
      return s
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
      printf "%s\t%d\t%s\t%s\t%s\t%s\t%s\t%s\n", slug, num, genre, id, heading, status, path, anchor
    }
    BEGIN {
      id = ""; genre = ""; status = ""; heading = ""; anchor = ""; meta = 0
      for (_i = 1; _i < 256; _i++) _ord[sprintf("%c", _i)] = _i
    }
    NR == 1 && /^---$/ { fm = 1; next }
    fm && /^---$/ { fm = 0; next }
    fm && /^genre:/ {
      line = $0
      sub(/^genre:[[:space:]]*/, "", line)
      genre = yunquote(line)
      next
    }
    fm { next }
    {
      if (is_atx($0)) {
        line = atx_line($0)
        sl = assign_slug(atx_text($0))
        if (line ~ /^## ADR-[0-9]+$/ || line ~ /^## ADR-[0-9]+ /) {
          flush()
          rest = substr(line, 4)
          id = rest
          sub(/ .*/, "", id)
          heading = ""
          if (length(rest) > length(id)) heading = substr(rest, length(id) + 2)
          anchor = sl
          status = ""
          meta = 1
          next
        }
        if (meta && line ~ /^### /) meta = 0
        next
      }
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
  if [[ -n "$tr_skip" ]]; then
    d_pwd="$(cd "${d%/}" && pwd)"
    if [[ "$d_pwd" == "$tr_skip" ]]; then
      continue
    fi
  fi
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

encode_link_path() {
  local path="$1"
  local enc="" i=0 c hex n
  n=${#path}
  while [[ "$i" -lt "$n" ]]; do
    c="${path:$i:1}"
    case "$c" in
      '%' | '#' | '?' | '(' | ')' | '|' | ' ' | $'\t')
        printf -v hex '%02X' "'$c"
        enc="${enc}%${hex}"
        ;;
      *)
        enc="${enc}${c}"
        ;;
    esac
    i=$((i + 1))
  done
  printf '%s' "$enc"
}

adr_link_cell() {
  printf '[%s](%s#%s)' "$1" "$(encode_link_path "$2")" "$3"
}

sorted="$tmp/sorted"
LC_ALL=C sort -t "$(printf '\t')" -k1,1 -k2,2n "$rows" >"$sorted"

if [[ "$labels" == "en" ]]; then
  index_title='# ADR index'
  index_intro='List of genres and ADRs. Status and location are generated from the files in this directory. Do not edit by hand.'
  index_header='| Genre | ADR | Heading | Status | Location |'
else
  index_title='# ADR 索引'
  index_intro='ジャンルと ADR の一覧。状態と所在はこのディレクトリのファイルから作る。手で編集しない。'
  index_header='| ジャンル | ADR | 見出し | 状態 | 所在 |'
fi
{
  printf '%s\n' "$index_title"
  printf '\n'
  printf '%s\n' "$index_intro"
  printf '\n'
  if [[ -n "$tr_link" ]]; then
    printf '%s\n' "$tr_link"
    printf '\n'
  fi
  printf '%s\n' "$index_header"
  printf '%s\n' '| --- | --- | --- | --- | --- |'
  while IFS="$(printf '\t')" read -r slug num display id heading status path anchor; do
    [[ -n "$slug" ]] || continue
    printf '| %s | %s | %s | %s | %s |\n' \
      "$(cell "$display")" "$(cell "$(adr_link_cell "$id" "$path" "$anchor")")" \
      "$(cell "$heading")" "$(cell "$status")" "$(cell "$path")"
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
