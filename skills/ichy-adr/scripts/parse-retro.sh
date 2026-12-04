#!/usr/bin/env bash
# Print the decision blocks of one RETRO.
#
#   parse-retro.sh <retro.md>
#
# Only the "## 決定と理由" section is read. Each "### D-<digits> <title>"
# block becomes:
#
#   id: D-001
#   title: ...
#   背景: ...
#   決定: ...
#   理由: ...
#   影響: ...
#
# Blocks are separated by a blank line. A missing decision section exits 1.
# A duplicate id exits 1. A symlink is refused.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'EOF'
Print decision blocks from one RETRO.

  parse-retro.sh <retro.md>

Reads only the "## 決定と理由" section. Duplicate ids exit 1.
EOF
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi
if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

target="$(adr_require_path parse-retro "$1")" || exit 1
if [[ ! -f "$target" ]]; then
  echo "parse-retro: not a file: $target" >&2
  exit 1
fi

awk '
  function flush() {
    if (id == "") return
    if (n > 0) printf "\n"
    n++
    printf "id: %s\n", id
    printf "title: %s\n", title
    printf "背景: %s\n", bg
    printf "決定: %s\n", dc
    printf "理由: %s\n", rs
    printf "影響: %s\n", im
    id = ""
    title = ""
    bg = ""
    dc = ""
    rs = ""
    im = ""
  }
  function mark(did) {
    if (index("," seen ",", "," did ",") > 0) {
      printf "parse-retro: duplicate decision: %s\n", did > "/dev/stderr"
      exit 1
    }
    seen = seen "," did
  }
  function field_value(line, label) {
    prefix = "- " label ":"
    if (index(line, prefix) != 1) return 0
    value = substr(line, length(prefix) + 1)
    sub(/^[[:space:]]+/, "", value)
    if (label == "背景") bg = value
    else if (label == "決定") dc = value
    else if (label == "理由") rs = value
    else if (label == "影響") im = value
    return 1
  }
  BEGIN { insec = 0; saw = 0; n = 0; id = ""; seen = "" }
  /^## / {
    if ($0 ~ /^## 決定と理由[[:space:]]*$/) {
      insec = 1
      saw = 1
      next
    }
    if (insec) {
      flush()
      insec = 0
    }
  }
  insec && /^### / {
    flush()
    if ($0 ~ /^### D-[0-9]+([[:space:]]|$)/) {
      line = $0
      sub(/^###[[:space:]]+/, "", line)
      id = line
      sub(/[[:space:]].*/, "", id)
      title = ""
      if (length(line) > length(id)) title = substr(line, length(id) + 2)
      mark(id)
      bg = ""
      dc = ""
      rs = ""
      im = ""
    }
    next
  }
  insec && id != "" && $0 !~ /^[[:space:]]*$/ {
    if (field_value($0, "背景")) next
    if (field_value($0, "決定")) next
    if (field_value($0, "理由")) next
    if (field_value($0, "影響")) next
    printf "parse-retro: multiline field\n" > "/dev/stderr"
    exit 1
  }
  END {
    if (!saw) {
      print "parse-retro: no decision section" > "/dev/stderr"
      exit 1
    }
    flush()
  }
' "$target"
