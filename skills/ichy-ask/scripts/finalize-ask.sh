#!/usr/bin/env bash
# Check or close an ASK record.
#
#   finalize-ask.sh <ask-file> --check
#   finalize-ask.sh <ask-file> --status <in-progress|ready|done|abandoned>
#
# --check prints the status and the question counts, and exits 1 while a question
# has no answer (so a summarised-but-unwritten interview is visible).
# --status done and --status ready refuse while an unanswered Q remains, so
# "answered only in the chat" cannot be closed silently. ready marks an interview
# that is finished and waits for implementation (ichy-execute turns it into done
# when it writes the SPEC). --status in-progress reopens a closed record.
#
# Exit: 0 ok (check: all answered) / 1 refusal or unanswered questions /
#       2 usage error.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Check or change the status of an ASK record.

  finalize-ask.sh <ask-file> --check
  finalize-ask.sh <ask-file> --status <in-progress|ready|done|abandoned>

--check prints status/questions/answered/unanswered and exits 1 while a question
has no answer. --status done and --status ready are refused while an unanswered
Q remains.
EOF
}

die() {
  echo "finalize-ask: $*" >&2
  exit 1
}

die_usage() {
  usage
  exit 2
}

file=""
mode=""
status=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check)
      [[ -z "$mode" ]] || die_usage
      mode="check"
      shift
      ;;
    --status)
      [[ $# -ge 2 ]] || die_usage
      [[ -z "$mode" ]] || die_usage
      mode="status"
      status="$2"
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

[[ -n "$file" && -n "$mode" ]] || die_usage
case "$mode" in
  status)
    case "$status" in
      in-progress | ready | done | abandoned) ;;
      *) die_usage ;;
    esac
    ;;
esac

# --- validate the record -------------------------------------------------------
[[ -L "$file" ]] && die "refusing symlink: $file"
[[ -f "$file" ]] || die "not a file: $file"
base="${file##*/}"
[[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-.+-[0-9]+-ASK\.md$ ]] ||
  die "not an ASK record name: $base"
grep -qxF -- '## 質問と回答' "$file" || die "missing section: ## 質問と回答"

current_status="$(
  awk '
    NR == 1 && $0 == "---" { fm = 1; next }
    fm && $0 == "---" { exit }
    fm && /^status:/ { sub(/^status:[[:space:]]*/, ""); print; exit }
  ' "$file"
)"
[[ -n "$current_status" ]] || die "missing frontmatter status: $file"

# --- count the questions (HTML comments are examples, not questions) -----------
report="$(
  awk '
    /^<!--/ { c = 1 }
    c { if (/-->/) c = 0; next }
    /^### Q-[0-9]+/ {
      if (num != "") { total++; if (!ans) open = open " " "Q-" num }
      match($0, /Q-[0-9]+/)
      num = substr($0, RSTART + 2, RLENGTH - 2)
      ans = 0
      next
    }
    num != "" && /^## / {
      total++
      if (!ans) open = open " " "Q-" num
      num = ""
      next
    }
    num != "" && /^- 回答:/ {
      line = $0
      sub(/^- 回答:[[:space:]]*/, "", line)
      if (line != "") ans = 1
    }
    END {
      if (num != "") { total++; if (!ans) open = open " " "Q-" num }
      sub(/^ /, "", open)
      printf "%d\t%d\t%s\n", total, total - (open == "" ? 0 : split(open, tmp, " ")), open
    }
  ' "$file"
)"
IFS=$'\t' read -r total answered unanswered_ids <<<"$report"
unanswered=0
if [[ -n "$unanswered_ids" ]]; then
  unanswered="$(printf '%s\n' "$unanswered_ids" | wc -w | tr -d '[:space:]')"
fi
[[ "$total" =~ ^[0-9]+$ ]] || die "could not count questions: $file"

if [[ "$mode" == "check" ]]; then
  printf 'status: %s\n' "$current_status"
  printf 'questions: %s\n' "$total"
  printf 'answered: %s\n' "$answered"
  printf 'unanswered: %s\n' "$unanswered"
  if [[ "$total" -lt 1 ]]; then
    echo "finalize-ask: no question blocks in $base" >&2
    exit 1
  fi
  if [[ "$unanswered" -gt 0 ]]; then
    printf 'unanswered ids: %s\n' "$unanswered_ids" >&2
    exit 1
  fi
  exit 0
fi

if [[ "$status" == "done" || "$status" == "ready" ]]; then
  if [[ "$total" -lt 1 ]]; then
    die "cannot close with $status: no question blocks in $base"
  fi
  if [[ "$unanswered" -gt 0 ]]; then
    die "cannot close with $status: unanswered $unanswered_ids (record the answer, or use --status abandoned)"
  fi
fi

dir="$(cd "$(dirname "$file")" && pwd)"
out_file="$(mktemp "$dir/.ask-status.XXXXXX")"
trap 'rm -f "$out_file"' EXIT

if ! awk -v st="$status" '
  NR == 1 && $0 == "---" { fm = 1; print; next }
  fm && $0 == "---" { fm = 0; print; next }
  fm && /^status:/ && !set { print "status: " st; set = 1; next }
  { print }
  END { if (!set) exit 4 }
' "$file" >"$out_file"; then
  die "missing frontmatter status: $file"
fi

mv "$out_file" "$file"
chmod 600 "$file"
printf 'status: %s\n' "$status"
