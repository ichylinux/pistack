#!/usr/bin/env bash
# Print the handoff items of one RETRO.
#
#   parse-handoff.sh <retro.md>
#
# Reads only the "## 次回への申し送り" section and prints one line per item:
#
#   H-001<TAB><memo path or -><TAB><text>
#
# The second column is the task memo (an ASK file in <cwd>/.pistack/sessions)
# that already carries this item, or "-". Run it from the project root.
# No section, an unfilled template, or "なし" prints nothing and exits 0.
# A section that cannot be read for certain exits 1: an unterminated HTML comment
# or code fence, or a handoff heading other than "## 次回への申し送り". A symlink
# is refused.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"

usage() {
  cat >&2 <<'USAGE'
Print the handoff items of one RETRO.

  parse-handoff.sh <retro.md>

Prints "H-001<TAB><memo path or -><TAB><text>" per item. Run it from the
project root.
USAGE
}

if [[ $# -eq 1 && ( "$1" == "-h" || "$1" == "--help" ) ]]; then
  usage
  exit 0
fi
if [[ $# -ne 1 ]]; then
  usage
  exit 2
fi

target="$(adr_require_path parse-handoff "$1")" || exit 1
if [[ ! -f "$target" ]]; then
  echo "parse-handoff: not a file: $target" >&2
  exit 1
fi

items="$(handoff_items parse-handoff "$target")" || exit 1
[[ -n "$items" ]] || exit 0
while IFS=$'\t' read -r id text; do
  memo="$(handoff_find_memo "$(handoff_source_line "$target" "$id" "$text")" "$PWD/.pistack/sessions")" || memo="-"
  printf '%s\t%s\t%s\n' "$id" "$memo" "$text"
done <<<"$items"
