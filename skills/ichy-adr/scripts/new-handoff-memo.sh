#!/usr/bin/env bash
# Save one piece of unfinished work from RETRO handoff items as a task memo.
#
#   new-handoff-memo.sh --title "<title>" --work "<what to do>" \
#     --background "<why it is left>" --state "<what the current code shows>" \
#     --source <retro.md> <H-001> [--source <retro.md> <H-002> ...]
#
# The memo is an ASK file made by new-ask-file.sh in <cwd>/.pistack/sessions with
# status: in-progress and one unanswered question, so the list ichy-mode shows
# without a request offers it. Run it from the project root. $ASK_DIR is ignored,
# because that list reads only the project's own directory.
# Repeat --source when the same work appears in several items or RETROs. The
# original text of each item is copied from the RETRO; the RETRO path is not.
#
# The title must give a slug that no session file has. Otherwise the memo would
# join that session: the script removes what it made and exits 1 with
# "slug already used". Titles are cut to 40 characters for the slug.
# Prints the absolute path. Any failure leaves no memo behind.
# Exit: 0 saved / 1 refusal or failure / 2 usage error.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"
ask_scripts="$script_dir/../../ichy-ask/scripts"

usage() {
  cat >&2 <<'USAGE'
Save one piece of unfinished work from RETRO handoff items as a task memo.

  new-handoff-memo.sh --title "<title>" --work "<what to do>"
    --background "<why it is left>" --state "<what the current code shows>"
    --source <retro.md> <H-001> [--source <retro.md> <H-002> ...]

Run it from the project root. Prints the absolute path of the new ASK file.
USAGE
}

die() {
  echo "new-handoff-memo: $*" >&2
  exit 1
}

one_line() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

title=""
work=""
background=""
state=""
src_files=()
src_ids=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --title | --work | --background | --state)
      [[ $# -ge 2 ]] || { usage; exit 2; }
      value="$(one_line "$2")"
      case "$1" in
        --title) title="$value" ;;
        --work) work="$value" ;;
        --background) background="$value" ;;
        --state) state="$value" ;;
      esac
      shift 2
      ;;
    --source)
      [[ $# -ge 3 && "$3" =~ ^H-[0-9]+$ ]] || { usage; exit 2; }
      src_files+=("$2")
      src_ids+=("$3")
      shift 3
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
if [[ -z "$title" || -z "$work" || -z "$background" || -z "$state" || ${#src_files[@]} -eq 0 ]]; then
  usage
  exit 2
fi

# Read every source before creating anything.
sources=""
i=0
while [[ "$i" -lt ${#src_files[@]} ]]; do
  id="${src_ids[$i]}"
  file="$(adr_require_path new-handoff-memo "${src_files[$i]}")" || exit 1
  [[ -f "$file" ]] || die "not a file: $file"
  items="$(handoff_items new-handoff-memo "$file")" || exit 1
  text="$(printf '%s\n' "$items" | awk -F '\t' -v id="$id" '$1 == id { print substr($0, length(id) + 2) }')"
  [[ -n "$text" ]] || die "no such handoff item: $id in $file"
  sources="$sources$(handoff_source_line "$file" "$id" "$text")"$'\n'
  i=$((i + 1))
done

memo=""
work_dir="$(mktemp -d)"
saved=0
cleanup() {
  rm -rf "$work_dir"
  if [[ "$saved" -ne 1 && -n "$memo" ]]; then
    rm -f -- "$memo"
  fi
}
trap cleanup EXIT

memo="$(ASK_DIR="" bash "$ask_scripts/new-ask-file.sh" -- "$title")" || die "cannot create the memo"
if [[ ! "$memo" =~ -001-ASK\.md$ ]]; then
  slug="$(front_slug "$memo")"
  die "slug already used: $slug (choose another title)"
fi

{
  printf '## 目的\n\n'
  printf -- '- 明らかにしたいこと: 前のセッションから残った下の作業を、どの範囲で行うか\n'
  printf -- '- 回答の使い道: SPEC と実装\n\n'
  printf '## 前提\n\n'
  printf -- '- 作業: %s\n' "$work"
  printf -- '- 背景: %s\n' "$background"
  printf -- '- 現状（%s に確認）: %s\n' "$(date +%Y-%m-%d)" "$state"
  printf '%s\n' "$sources"
} >"$work_dir/head"

awk -v head="$work_dir/head" '
  $0 == "## 目的" {
    while ((getline line < head) > 0) print line
    skip = 1
    next
  }
  $0 == "## 質問と回答" { skip = 0; found = 1 }
  !skip { print }
  END { if (!found) exit 1 }
' "$memo" >"$work_dir/memo" || die "unexpected ASK template"
cat "$work_dir/memo" >"$memo" || die "cannot write the memo"

bash "$ask_scripts/append-ask-answer.sh" "$memo" \
  --question "前提の「作業」に書いた範囲で進めてよいか" --answer "" \
  --why "振り返りの申し送りから自動で起こしたメモで、範囲をユーザが確かめていないため" \
  --options "この範囲で進める / 範囲を変える / 行わない / 別のタスクを選び直す" \
  --target "SPEC" >/dev/null || die "cannot write the question"

saved=1
printf '%s\n' "$memo"
