#!/usr/bin/env bash
# Write one Q&A into an ASK record on the turn the answer is given.
#
#   append-ask-answer.sh <ask-file> --question "<question>" --answer "<answer>" \
#     [--why "<why>"] [--options "<options>"] \
#     [--confidence 確定|暫定|未回答] [--target "<reflection target>"] \
#     [--notes "<notes>"]
#
# The first Q block without an answer (the template's Q-001 in a fresh record) is
# filled in place; once every block is answered, a new Q-### is inserted before
# "## わかったこと". The Q id that was written is printed on stdout.
#
# Multi-line values are kept in one list item (continuation lines are indented by
# two spaces), so an answer cannot break the block structure.
#
# Exit: 0 written / 1 refusal (bad file, closed record, contradictory answer) /
#       2 usage error.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Write one Q&A into an ASK record.

  append-ask-answer.sh <ask-file> --question "<question>" --answer "<answer>"
    [--why "<why>"] [--options "<options>"]
    [--confidence 確定|暫定|未回答] [--target "<reflection target>"]
    [--notes "<notes>"]

The first block without an answer is filled; otherwise a new Q-### is added
before "## わかったこと". Prints the Q id (e.g. Q-001). Run it for every answer,
before moving to the next question.
EOF
}

die() {
  echo "append-ask-answer: $*" >&2
  exit 1
}

die_usage() {
  usage
  exit 2
}

file=""
question_given=0
answer_given=0
question=""
answer=""
why="なし"
options="なし"
confidence=""
target_field="なし"
notes="なし"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --question)
      [[ $# -ge 2 ]] || die_usage
      question="$2"
      question_given=1
      shift 2
      ;;
    --answer)
      [[ $# -ge 2 ]] || die_usage
      answer="$2"
      answer_given=1
      shift 2
      ;;
    --why)
      [[ $# -ge 2 ]] || die_usage
      why="$2"
      shift 2
      ;;
    --options)
      [[ $# -ge 2 ]] || die_usage
      options="$2"
      shift 2
      ;;
    --confidence)
      [[ $# -ge 2 ]] || die_usage
      confidence="$2"
      shift 2
      ;;
    --target)
      [[ $# -ge 2 ]] || die_usage
      target_field="$2"
      shift 2
      ;;
    --notes)
      [[ $# -ge 2 ]] || die_usage
      notes="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      die_usage
      ;;
    *)
      [[ -z "$file" ]] || die_usage
      file="$1"
      shift
      ;;
  esac
done

[[ -n "$file" ]] || die_usage
[[ "$question_given" -eq 1 ]] || die_usage
[[ "$answer_given" -eq 1 ]] || die_usage

# --- validate the record -------------------------------------------------------
[[ -L "$file" ]] && die "refusing symlink: $file"
[[ -f "$file" ]] || die "not a file: $file"
base="${file##*/}"
[[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-.+-[0-9]+-ASK\.md$ ]] ||
  die "not an ASK record name: $base"
grep -qxF -- '## 質問と回答' "$file" || die "missing section: ## 質問と回答"
grep -qxF -- '## わかったこと' "$file" || die "missing section: ## わかったこと"

# The record must be open: a closed record would keep a stale status.
current_status="$(
  awk '
    NR == 1 && $0 == "---" { fm = 1; next }
    fm && $0 == "---" { exit }
    fm && /^status:/ { sub(/^status:[[:space:]]*/, ""); print; exit }
  ' "$file"
)"
case "$current_status" in
  ready | done | abandoned)
    die "record is closed (status: $current_status); reopen it with finalize-ask.sh --status in-progress"
    ;;
esac

# --- normalize the values -----------------------------------------------------
fold_oneline() {
  printf '%s' "$1" | tr '\n\r\t' '   ' |
    sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

trim_blank_lines() { # drop leading/trailing blank lines
  awk '{ line[NR] = $0 } NF { last = NR }
    END { for (i = 1; i <= last; i++) print line[i] }'
}

render_field() { # <label> <value>
  local label="$1" value="$2" first=1 line
  value="$(printf '%s' "$2" | sed -e 's/\r$//' -e 's/[[:space:]]*$//' | trim_blank_lines)"
  if [[ -z "$value" ]]; then
    printf -- '- %s:\n' "$label"
    return 0
  fi
  while IFS= read -r line; do
    if [[ "$first" -eq 1 ]]; then
      printf -- '- %s: %s\n' "$label" "$line"
      first=0
    else
      printf '  %s\n' "$line"
    fi
  done <<<"$value"
}

question="$(fold_oneline "$question")"
[[ -n "$question" ]] || die "question must not be empty"

answer="$(printf '%s' "$answer" | sed -e 's/\r$//' -e 's/[[:space:]]*$//' | trim_blank_lines)"
if [[ -z "$answer" ]]; then
  [[ -z "$confidence" || "$confidence" == "未回答" ]] ||
    die "empty answer cannot have confidence: $confidence"
  confidence="未回答"
else
  [[ -z "$confidence" ]] && confidence="確定"
  case "$confidence" in
    確定 | 暫定) ;;
    未回答) die "non-empty answer cannot have confidence: 未回答" ;;
    *) die "unknown confidence: $confidence (確定 / 暫定 / 未回答)" ;;
  esac
fi

# --- pick the block to write --------------------------------------------------
scan_blocks() { # print "<number>\t<answered>" per block, ignoring HTML comments
  awk '
    /^<!--/ { c = 1 }
    c { if (/-->/) c = 0; next }
    /^### Q-[0-9]+/ {
      if (num != "") print num "\t" (ans ? 1 : 0)
      match($0, /Q-[0-9]+/)
      num = substr($0, RSTART + 2, RLENGTH - 2)
      ans = 0
      next
    }
    num != "" && /^## / { print num "\t" (ans ? 1 : 0); num = ""; next }
    num != "" && /^- 回答:/ {
      line = $0
      sub(/^- 回答:[[:space:]]*/, "", line)
      if (line != "") ans = 1
    }
    END { if (num != "") print num "\t" (ans ? 1 : 0) }
  ' "$1"
}

existing="$(scan_blocks "$file")"
target=""
max=0
if [[ -n "$existing" ]]; then
  while IFS=$'\t' read -r n answered; do
    [[ -n "$n" && "$n" =~ ^[0-9]+$ ]] || continue
    if ((10#$n > max)); then max=$((10#$n)); fi
    if [[ -z "$target" && "$answered" == "0" ]]; then target="$n"; fi
  done <<<"$existing"
fi

if [[ -n "$target" ]]; then
  mode="fill"
  qid="Q-$target"
else
  mode="append"
  printf -v target '%03d' $((max + 1))
  qid="Q-$target"
fi

# --- build the block and splice it in -----------------------------------------
dir="$(cd "$(dirname "$file")" && pwd)"
block_file="$(mktemp "$dir/.ask-block.XXXXXX")"
out_file="$(mktemp "$dir/.ask-out.XXXXXX")"
trap 'rm -f "$block_file" "$out_file"' EXIT

{
  printf '### %s %s\n\n' "$qid" "$question"
  render_field 'なぜ聞くか' "$why"
  render_field '選択肢' "$options"
  render_field '回答' "$answer"
  render_field '確度' "$confidence"
  render_field '反映先' "$target_field"
  render_field '備考' "$notes"
  printf '\n'
} >"$block_file"

if [[ "$mode" == "fill" ]]; then
  if ! awk -v qid="$qid" -v blockfile="$block_file" '
    BEGIN { while ((getline line < blockfile) > 0) block = block line "\n" }
    /^<!--/ { c = 1; print; next }
    c { if (/-->/) c = 0; print; next }
    skip {
      if ($0 ~ /^## / || $0 ~ /^### /) { skip = 0 } else { next }
    }
    $0 ~ ("^### " qid "([[:space:]]|$)") {
      printf "%s", block
      skip = 1
      found = 1
      next
    }
    { print }
    END { if (!found) exit 3 }
  ' "$file" >"$out_file"; then
    die "question block disappeared: $qid"
  fi
else
  awk -v blockfile="$block_file" '
    BEGIN { while ((getline line < blockfile) > 0) block = block line "\n" }
    !done && $0 == "## わかったこと" { printf "%s", block; done = 1 }
    { print }
    END { if (!done) printf "%s", block }
  ' "$file" >"$out_file"
fi

mv "$out_file" "$file"
chmod 600 "$file"
rm -f "$block_file"
printf '%s\n' "$qid"
