#!/usr/bin/env bash
# Write one ADR into a genre file and rebuild the index.
#
#   apply-adr.sh --docs <dir> --genre <slug> --adr ADR-NNN --heading <text> \
#     --background <text> --decision <text> --reason <text> --impact <text> \
#     [--title <genre title>] [--status <status>] [--source <label>] \
#     [--history <text>] [--clear-history] [--new-genre] [--part <part>] \
#     [--replace] [--supersedes "ADR-001 ADR-002"]
#
# --adr next picks the id: the largest ADR id across every part of the genre
# (or the flat file) plus one, three digits or more; ADR-001 for a new genre.
# It then prints "adr=<id>" TAB "<absolute genre file>" instead of the path.
# An explicit id that already exists in the genre needs --replace, or the
# script exits 1 with "adr already exists" and changes nothing. --replace with
# an id that does not exist exits 1 with "adr not found". --replace with
# --adr next is a usage error.
# A genre that does not exist yet requires --new-genre. Reusing an existing
# genre must not pass --new-genre. --new-genre with --part is a usage error.
# A new genre is always a flat file. The same ADR id is rewritten in place.
# --supersedes appends the new ADR and marks each listed ADR in the same file
# as superseded, adding "- superseded-by: <new id>" after its status line.
# The listed ids must exist in the target file with a status line. An id that
# lives in another part is an error. Running it twice keeps one such line.
# --supersedes with --new-genre, or with an id equal to --adr, is a usage error.
# --title on a split genre updates the display name of every part.
# --history replaces the whole narrative section. Omitting it keeps an
# existing narrative. Pass the previous narrative again to keep it.
# --clear-history removes it. The two flags conflict.
# --source must not contain a slash. The index is <dir>/README.md.
# New directories are mode 755. Written files are mode 644.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
Write one ADR into a genre file and rebuild the index.

  apply-adr.sh --docs <dir> --genre <slug> --adr ADR-NNN --heading <text> \
    --background <text> --decision <text> --reason <text> --impact <text> \
    [--title <genre title>] [--status <status>] [--source <label>] \
    [--history <text>] [--clear-history] [--new-genre] [--part <part>] \
    [--replace] [--supersedes "ADR-001 ADR-002"]

A new genre requires --new-genre. --adr next numbers a new ADR and prints
adr=<id><TAB><genre file>. Rewriting an existing id in place needs --replace.
--supersedes marks the listed ADRs in the same file as superseded.
--source must not be a path. Prints the absolute path of the genre file.
EOF
}

docs=""
genre=""
adr=""
heading=""
background=""
decision=""
reason=""
impact=""
title=""
status=""
source=""
history=""
clear_history=0
new_genre=0
replace=0
part=""
supersedes=" "
have_background=0
have_decision=0
have_reason=0
have_impact=0
have_title=0
have_status=0
have_source=0
have_history=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "apply-adr: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --genre)
      [[ $# -ge 2 ]] || { echo "apply-adr: --genre needs a value" >&2; exit 2; }
      genre="$2"
      shift 2
      ;;
    --adr)
      [[ $# -ge 2 ]] || { echo "apply-adr: --adr needs a value" >&2; exit 2; }
      adr="$2"
      shift 2
      ;;
    --heading)
      [[ $# -ge 2 ]] || { echo "apply-adr: --heading needs a value" >&2; exit 2; }
      heading="$2"
      shift 2
      ;;
    --background)
      [[ $# -ge 2 ]] || { echo "apply-adr: --background needs a value" >&2; exit 2; }
      background="$2"
      have_background=1
      shift 2
      ;;
    --decision)
      [[ $# -ge 2 ]] || { echo "apply-adr: --decision needs a value" >&2; exit 2; }
      decision="$2"
      have_decision=1
      shift 2
      ;;
    --reason)
      [[ $# -ge 2 ]] || { echo "apply-adr: --reason needs a value" >&2; exit 2; }
      reason="$2"
      have_reason=1
      shift 2
      ;;
    --impact)
      [[ $# -ge 2 ]] || { echo "apply-adr: --impact needs a value" >&2; exit 2; }
      impact="$2"
      have_impact=1
      shift 2
      ;;
    --title)
      [[ $# -ge 2 ]] || { echo "apply-adr: --title needs a value" >&2; exit 2; }
      title="$2"
      have_title=1
      shift 2
      ;;
    --status)
      [[ $# -ge 2 ]] || { echo "apply-adr: --status needs a value" >&2; exit 2; }
      status="$2"
      have_status=1
      shift 2
      ;;
    --source)
      [[ $# -ge 2 ]] || { echo "apply-adr: --source needs a value" >&2; exit 2; }
      source="$2"
      have_source=1
      shift 2
      ;;
    --history)
      [[ $# -ge 2 ]] || { echo "apply-adr: --history needs a value" >&2; exit 2; }
      history="$2"
      have_history=1
      shift 2
      ;;
    --clear-history)
      clear_history=1
      shift
      ;;
    --new-genre)
      new_genre=1
      shift
      ;;
    --replace)
      replace=1
      shift
      ;;
    --part)
      [[ $# -ge 2 ]] || { echo "apply-adr: --part needs a value" >&2; exit 2; }
      part="$2"
      shift 2
      ;;
    --supersedes)
      [[ $# -ge 2 ]] || { echo "apply-adr: --supersedes needs a value" >&2; exit 2; }
      for sid in $2; do
        supersedes="${supersedes}${sid} "
      done
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "apply-adr: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" && -n "$genre" && -n "$adr" && -n "$heading" ]] || { usage; exit 2; }
[[ "$have_background" -eq 1 && "$have_decision" -eq 1 && "$have_reason" -eq 1 && "$have_impact" -eq 1 ]] || {
  usage
  exit 2
}

if [[ "$have_history" -eq 1 && "$clear_history" -eq 1 ]]; then
  echo "apply-adr: history flags conflict" >&2
  exit 2
fi
if [[ "$new_genre" -eq 1 && -n "$part" ]]; then
  echo "apply-adr: --new-genre cannot be combined with --part" >&2
  exit 2
fi
if [[ "$new_genre" -eq 1 && "$supersedes" != " " ]]; then
  echo "apply-adr: --new-genre cannot be combined with --supersedes" >&2
  exit 2
fi
for sid in $supersedes; do
  [[ "$sid" =~ ^ADR-[0-9]{3,}$ ]] || { echo "apply-adr: bad superseded id: $sid" >&2; exit 2; }
  if [[ "$sid" == "$adr" ]]; then
    echo "apply-adr: --supersedes must not repeat --adr" >&2
    exit 2
  fi
done
if [[ "$have_history" -eq 1 && -z "$history" ]]; then
  echo "apply-adr: history must not be empty" >&2
  exit 1
fi
if [[ "$have_status" -eq 1 && -z "$status" ]]; then
  echo "apply-adr: status must not be empty" >&2
  exit 1
fi
if [[ "$have_title" -eq 1 && -z "$title" ]]; then
  echo "apply-adr: title must not be empty" >&2
  exit 1
fi

one_line() {
  case "$2" in
    *$'\n'* | *$'\r'*)
      echo "apply-adr: $1 must be one line" >&2
      exit 1
      ;;
  esac
}

guard_body() {
  local name="$1" value="$2" line
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      '## '* | '### '*)
        echo "apply-adr: $name breaks the record" >&2
        exit 1
        ;;
    esac
  done <<<"$value"
}

one_line heading "$heading"
one_line adr "$adr"
adr_next=0
if [[ "$adr" == "next" ]]; then
  adr_next=1
  if [[ "$replace" -eq 1 ]]; then
    echo "apply-adr: --replace cannot be combined with --adr next" >&2
    exit 2
  fi
else
  [[ "$adr" =~ ^ADR-[0-9]{3,}$ ]] || { echo "apply-adr: bad adr id: $adr" >&2; exit 2; }
fi
valid_segment "$genre" || { echo "apply-adr: bad genre: $genre" >&2; exit 2; }
if [[ -n "$part" ]]; then
  valid_segment "$part" || { echo "apply-adr: bad part: $part" >&2; exit 2; }
fi
if [[ "$have_status" -eq 1 ]]; then
  one_line status "$status"
fi
if [[ "$have_source" -eq 1 ]]; then
  one_line source "$source"
  case "$source" in
    */* | *\\*)
      echo "apply-adr: source must not be a path" >&2
      exit 1
      ;;
  esac
fi
if [[ "$have_title" -eq 1 ]]; then
  one_line title "$title"
fi
guard_body background "$background"
guard_body decision "$decision"
guard_body reason "$reason"
guard_body impact "$impact"
if [[ "$have_history" -eq 1 ]]; then
  guard_body history "$history"
fi

docs="$(adr_require_path apply-adr "$docs")" || exit 1
if [[ -e "$docs" && ! -d "$docs" ]]; then
  echo "apply-adr: not a directory: $docs" >&2
  exit 1
fi

flat="$docs/$genre.md"
dirp="$docs/$genre"
if [[ -L "$flat" || -L "$dirp" ]]; then
  echo "apply-adr: refusing symlink: $genre" >&2
  exit 1
fi
if [[ -e "$flat" && ! -f "$flat" ]]; then
  echo "apply-adr: not a file: $flat" >&2
  exit 1
fi

flat_exists=0
dir_exists=0
[[ -f "$flat" ]] && flat_exists=1
[[ -d "$dirp" ]] && dir_exists=1
if [[ "$flat_exists" -eq 1 && "$dir_exists" -eq 1 ]]; then
  echo "apply-adr: ambiguous genre path: $genre" >&2
  exit 1
fi

genre_exists=0
if [[ "$flat_exists" -eq 1 || "$dir_exists" -eq 1 ]]; then
  genre_exists=1
fi
if [[ "$new_genre" -eq 1 && "$genre_exists" -eq 1 ]]; then
  echo "apply-adr: genre already exists: $genre" >&2
  exit 1
fi
if [[ "$new_genre" -eq 0 && "$genre_exists" -eq 0 ]]; then
  echo "apply-adr: refusing new genre: $genre" >&2
  exit 1
fi

if [[ -n "$part" ]]; then
  if [[ "$flat_exists" -eq 1 ]]; then
    echo "apply-adr: genre is a file: $genre" >&2
    exit 1
  fi
  target="$dirp/$part.md"
else
  if [[ "$dir_exists" -eq 1 ]]; then
    echo "apply-adr: genre is a directory: $genre" >&2
    exit 1
  fi
  target="$flat"
fi
if [[ -L "$target" ]]; then
  echo "apply-adr: refusing symlink: $target" >&2
  exit 1
fi
if [[ -e "$target" && ! -f "$target" ]]; then
  echo "apply-adr: not a file: $target" >&2
  exit 1
fi

# ジャンルの全ファイル（フラットファイル、または分割後の全 part）の ADR id の最大番号
genre_max_adr() {
  local files=() f base max=0 n
  if [[ "$flat_exists" -eq 1 ]]; then
    files=("$flat")
  elif [[ "$dir_exists" -eq 1 ]]; then
    for f in "$dirp"/*.md; do
      [[ -f "$f" ]] || continue
      base="$(basename "$f")"
      is_index_basename "$base" && continue
      files+=("$f")
    done
  fi
  [[ ${#files[@]} -gt 0 ]] || { printf '0\n'; return 0; }
  while IFS= read -r n; do
    [[ -n "$n" ]] || continue
    n=$((10#$n))
    ((n > max)) && max=$n
  done < <(awk '
    /^[ \t]*(```|~~~)/ { fence = !fence; next }
    !fence && /^## ADR-[0-9]+([ \t]|$)/ { id = $2; sub(/^ADR-/, "", id); print id }
  ' "${files[@]}")
  printf '%s\n' "$max"
}
if [[ "$adr_next" -eq 1 ]]; then
  next_n=$(( $(genre_max_adr) + 1 ))
  printf -v adr 'ADR-%03d' "$next_n"
fi

section_exists() {
  awk -v id="$2" '
    BEGIN { found = 0 }
    {
      p = "## " id
      if ($0 == p || index($0, p " ") == 1) { found = 1; exit }
    }
    END { exit(found ? 0 : 1) }
  ' "$1"
}

section_field() {
  awk -v id="$2" -v key="$3" '
    BEGIN { f = 0 }
    {
      p = "## " id
      if ($0 == p || index($0, p " ") == 1) { f = 1; next }
      if (f && ($0 ~ /^## / || $0 ~ /^### /)) exit
      prefix = "- " key ":"
      if (f && index($0, prefix) == 1) {
        line = substr($0, length(prefix) + 1)
        sub(/^[[:space:]]+/, "", line)
        print line
        exit
      }
    }
  ' "$1"
}

section_history() {
  awk -v id="$2" '
    BEGIN { f = 0; h = 0; body = 0 }
    {
      p = "## " id
      if ($0 == p || index($0, p " ") == 1) { f = 1; next }
      if (f && $0 ~ /^## /) exit
      if (f && $0 ~ /^### 経緯[[:space:]]*$/) { h = 1; next }
      if (h && $0 ~ /^### /) exit
      if (h && !body && $0 ~ /^[[:space:]]*$/) next
      if (h) { body = 1; print }
    }
  ' "$1"
}

sibling_title=""
if [[ -n "$part" && -d "$dirp" ]]; then
  nullglob_was=0
  shopt -q nullglob && nullglob_was=1
  shopt -s nullglob
  first_sib=""
  for sib in "$dirp"/*.md; do
    base="$(basename "$sib")"
    if is_index_basename "$base"; then
      continue
    fi
    if [[ -L "$sib" ]]; then
      echo "apply-adr: refusing symlink: $sib" >&2
      exit 1
    fi
    if [[ "$base" != "$part.md" ]] && section_exists "$sib" "$adr"; then
      echo "apply-adr: adr is in another part: ${base%.md}" >&2
      exit 1
    fi
    for sid in $supersedes; do
      if section_exists "$sib" "$sid"; then
        echo "apply-adr: adr is in another part: ${base%.md}" >&2
        exit 1
      fi
    done
    if [[ -z "$first_sib" || "$base" < "$first_sib" ]]; then
      first_sib="$base"
      sibling_title="$(front_genre "$sib")"
    fi
  done
  if [[ "$nullglob_was" -eq 0 ]]; then
    shopt -u nullglob
  fi
fi

adr_exists_here=0
if [[ -f "$target" ]] && section_exists "$target" "$adr"; then
  adr_exists_here=1
fi
if [[ "$adr_exists_here" -eq 1 && "$replace" -eq 0 ]]; then
  echo "apply-adr: adr already exists: $adr (pass --replace to rewrite it in place)" >&2
  exit 1
fi
if [[ "$adr_exists_here" -eq 0 && "$replace" -eq 1 ]]; then
  echo "apply-adr: adr not found: $adr" >&2
  exit 1
fi

old_status=""
old_source=""
old_history=""
if [[ "$adr_exists_here" -eq 1 ]]; then
  old_status="$(section_field "$target" "$adr" status)"
  old_source="$(section_field "$target" "$adr" source)"
  old_history="$(section_history "$target" "$adr")"
fi

if [[ "$supersedes" != " " ]]; then
  for sid in $supersedes; do
    if [[ ! -f "$target" ]] || ! section_exists "$target" "$sid"; then
      echo "apply-adr: superseded adr not in file: $sid" >&2
      exit 1
    fi
    if [[ -z "$(section_field "$target" "$sid" status)" ]]; then
      echo "apply-adr: superseded adr has no status: $sid" >&2
      exit 1
    fi
  done
fi

if [[ "$have_status" -eq 1 ]]; then
  st="$status"
elif [[ -n "$old_status" ]]; then
  st="$old_status"
else
  st="accepted"
fi
if [[ "$have_source" -eq 1 ]]; then
  src="$source"
else
  src="$old_source"
fi
if [[ "$have_history" -eq 1 ]]; then
  hist="$history"
elif [[ "$clear_history" -eq 1 ]]; then
  hist=""
else
  hist="$old_history"
fi

if [[ "$have_title" -eq 1 ]]; then
  genre_title="$title"
elif [[ -f "$target" ]]; then
  genre_title="$(front_genre "$target")"
  [[ -n "$genre_title" ]] || genre_title="$genre"
elif [[ -n "$sibling_title" ]]; then
  genre_title="$sibling_title"
else
  genre_title="$genre"
fi

mark_superseded() {
  awk -v ids="$supersedes" -v newid="$adr" '
    function member(id,   n, tok, i) {
      n = split(ids, tok, /[[:space:]]+/)
      for (i = 1; i <= n; i++) if (tok[i] == id) return 1
      return 0
    }
    BEGIN { sup = 0; seen = 0 }
    /^## / {
      cur = ""
      if ($0 ~ /^## ADR-[0-9]+$/ || $0 ~ /^## ADR-[0-9]+ /) {
        cur = substr($0, 4)
        sub(/ .*/, "", cur)
      }
      sup = (cur != "" && cur != newid && member(cur))
      seen = 0
      print
      next
    }
    sup && index($0, "- status:") == 1 {
      print "- status: superseded"
      if (!seen) { print "- superseded-by: " newid; seen = 1 }
      next
    }
    sup && index($0, "- superseded-by:") == 1 {
      if (!seen) { print "- superseded-by: " newid; seen = 1 }
      next
    }
    { print }
  ' "$1"
}

superseded_by() {
  awk -v id="$2" '
    BEGIN { f = 0 }
    {
      p = "## " id
      if ($0 == p || index($0, p " ") == 1) { f = 1; next }
      if (f && $0 ~ /^## /) exit
      if (f && index($0, "- superseded-by: ") == 1) {
        sub(/^- superseded-by:[[:space:]]*/, "")
        print
        exit
      }
    }
  ' "$1"
}

write_field() {
  local key="$1" value="$2" line first=1
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ "$first" -eq 1 ]]; then
      printf -- '- %s: %s\n' "$key" "$line"
      first=0
    else
      printf -- '  %s\n' "$line"
    fi
  done <<<"$value"
}

rewrite_genre_title() {
  TITLE="$genre_title" awk '
    function yesc(s) {
      gsub(/\\/, "\\\\", s)
      gsub(/"/, "\\\"", s)
      return s
    }
    BEGIN { fm = 0; h1 = 0; title = ENVIRON["TITLE"] }
    NR == 1 && $0 == "---" { fm = 1; print; next }
    fm && $0 == "---" { fm = 0; print; next }
    fm && /^genre:/ { print "genre: \"" yesc(title) "\""; next }
    !fm && h1 == 0 && /^# / && !/^## / { print "# " title; h1 = 1; next }
    { print }
  ' "$1" >"$2"
}

tmp="$(mktemp -d)"
pub=""
bak=""
wrote=0
created_docs=0
created_dirp=0
sib_n=0
restore_apply() {
  local i
  [[ "$wrote" -eq 1 ]] || return 0
  if [[ "$created_docs" -eq 1 ]]; then
    rm -rf "$docs"
  else
    i=0
    while [[ "$i" -lt "$sib_n" ]]; do
      if [[ -f "${sib_bak[$i]}" ]]; then
        mv "${sib_bak[$i]}" "${sib_live[$i]}"
      fi
      i=$((i + 1))
    done
    if [[ -n "$bak" && -f "$bak" ]]; then
      mv "$bak" "$target"
    else
      rm -f "$target"
    fi
    if [[ "$created_dirp" -eq 1 ]]; then
      rm -rf "$dirp"
    fi
  fi
  wrote=0
}
cleanup_apply() {
  local i
  restore_apply
  [[ -n "$pub" ]] && rm -f "$pub"
  if [[ -n "$bak" && "$wrote" -eq 0 ]]; then
    rm -f "$bak"
  fi
  if [[ "$wrote" -eq 0 ]]; then
    i=0
    while [[ "$i" -lt "$sib_n" ]]; do
      rm -f "${sib_bak[$i]}"
      i=$((i + 1))
    done
  fi
  rm -rf "$tmp"
}
trap cleanup_apply EXIT
sec="$tmp/section.md"
{
  printf '## %s %s\n\n' "$adr" "$heading"
  printf -- '- id: %s\n' "$adr"
  printf -- '- status: %s\n' "$st"
  if [[ -n "$src" ]]; then
    printf -- '- source: %s\n' "$src"
  fi
  write_field "背景" "$background"
  write_field "決定" "$decision"
  write_field "理由" "$reason"
  write_field "影響" "$impact"
  if [[ -n "$hist" ]]; then
    printf '\n### 経緯\n\n%s\n' "$hist"
  fi
  printf '\n'
} >"$sec"

if [[ -d "$docs" ]]; then
  adr_refuse_indirect apply-adr "$docs" || exit 1
  bash "$script_dir/render-index.sh" --docs "$docs" --check >/dev/null
fi
if [[ ! -d "$docs" ]]; then
  mkdir -p "$docs"
  created_docs=1
fi
adr_refuse_indirect apply-adr "$docs" || exit 1
if [[ -L "$docs" || ! -d "$docs" ]]; then
  echo "apply-adr: refusing symlink: $docs" >&2
  exit 1
fi
if [[ "$created_docs" -eq 1 ]]; then
  chmod 755 "$docs"
fi
if [[ -n "$part" && ! -d "$dirp" ]]; then
  mkdir -p "$dirp"
  chmod 755 "$dirp"
  created_dirp=1
fi
adr_refuse_indirect apply-adr "$(dirname "$target")" || exit 1

if [[ -f "$target" ]]; then
  set +e
  awk -v id="$adr" -v secfile="$sec" '
    BEGIN {
      while ((getline line < secfile) > 0) sec = sec line "\n"
      close(secfile)
      skipping = 0
      replaced = 0
    }
    {
      if (skipping) {
        if ($0 ~ /^## /) skipping = 0
        else next
      }
      p = "## " id
      if ($0 == p || index($0, p " ") == 1) {
        printf "%s", sec
        skipping = 1
        replaced = 1
        next
      }
      print
    }
    END { if (!replaced) exit 3 }
  ' "$target" >"$tmp/out"
  rc=$?
  set -e
  if [[ "$rc" -eq 3 ]]; then
    cat "$target" "$sec" >"$tmp/out"
  elif [[ "$rc" -ne 0 ]]; then
    echo "apply-adr: rewrite failed" >&2
    exit 1
  fi
  if [[ "$supersedes" != " " ]]; then
    mark_superseded "$tmp/out" >"$tmp/out-sup"
    mv "$tmp/out-sup" "$tmp/out"
    for sid in $supersedes; do
      if [[ "$(superseded_by "$tmp/out" "$sid")" != "$adr" ]]; then
        echo "apply-adr: supersede failed: $sid" >&2
        exit 1
      fi
    done
  fi
  if [[ "$have_title" -eq 1 ]]; then
    rewrite_genre_title "$tmp/out" "$tmp/out2"
    mv "$tmp/out2" "$tmp/out"
  fi
else
  {
    printf -- '---\n'
    printf 'genre: "%s"\n' "$(yaml_escape "$genre_title")"
    printf 'slug: "%s"\n' "$(yaml_escape "$genre")"
    if [[ -n "$part" ]]; then
      printf 'part: "%s"\n' "$(yaml_escape "$part")"
    fi
    printf -- '---\n\n'
    printf '# %s\n\n' "$genre_title"
    cat "$sec"
  } >"$tmp/out"
fi

if [[ -f "$target" ]]; then
  bak="$(mktemp "$docs/.adr-bak.XXXXXX")"
  cp -p "$target" "$bak"
fi
pub="$(mktemp "$docs/.adr-write.XXXXXX")"
cat "$tmp/out" >"$pub"
mv "$pub" "$target"
pub=""
if [[ -f "$target" && ! -L "$target" ]]; then
  chmod 644 "$target"
fi
wrote=1
if [[ "$have_title" -eq 1 && -n "$part" ]]; then
  nullglob_was=0
  shopt -q nullglob && nullglob_was=1
  shopt -s nullglob
  for sib in "$dirp"/*.md; do
    base="$(basename "$sib")"
    is_index_basename "$base" && continue
    [[ "$base" == "$part.md" ]] && continue
    adr_require_regular_file apply-adr "$sib" || exit 1
    sbak="$(mktemp "$docs/.adr-bak.XXXXXX")"
    cp -p "$sib" "$sbak"
    sib_live[$sib_n]="$sib"
    sib_bak[$sib_n]="$sbak"
    sib_n=$((sib_n + 1))
    rewrite_genre_title "$sib" "$tmp/sib-out"
    cat "$tmp/sib-out" >"$sib"
    if [[ -f "$sib" && ! -L "$sib" ]]; then
      chmod 644 "$sib"
    fi
  done
  if [[ "$nullglob_was" -eq 0 ]]; then
    shopt -u nullglob
  fi
fi
set +e
bash "$script_dir/render-index.sh" --docs "$docs" >/dev/null
rc=$?
set -e
if [[ "$rc" -ne 0 ]]; then
  exit "$rc"
fi
wrote=0
if [[ -n "$bak" ]]; then
  rm -f "$bak"
  bak=""
fi
target_dir="$(cd "$(dirname "$target")" && pwd)"
if [[ "$adr_next" -eq 1 ]]; then
  printf 'adr=%s\t%s\n' "$adr" "$target_dir/$(basename "$target")"
else
  printf '%s\n' "$target_dir/$(basename "$target")"
fi
