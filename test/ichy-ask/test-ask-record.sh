#!/usr/bin/env bash
# append-ask-answer.sh / finalize-ask.sh の契約テスト。
# 「回答がチャットにしか残らない」経路を塞げているか（穴埋め・追加・未回答の検出・
# 閉じた記録の拒否）を検証する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NA="$ROOT/skills/ichy-ask/scripts/new-ask-file.sh"
AA="$ROOT/skills/ichy-ask/scripts/append-ask-answer.sh"
FA="$ROOT/skills/ichy-ask/scripts/finalize-ask.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-ask-record: FAIL: $*" >&2
  exit 1
}

assert_contains() { # <haystack> <needle> <msg>
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

assert_file_contains() { # <file> <needle> <msg>
  grep -qF -- "$2" "$1" || fail "$3"
}

count_file() { # <file> <fixed needle>
  grep -cF -- "$2" "$1" || true
}

outside_comments() { # <file>
  sed '/^<!--$/,/^-->$/d' "$1"
}

expect_exit() { # <expected> <command...>
  local want="$1" got=0
  shift
  "$@" >/dev/null 2>&1 || got=$?
  [[ "$got" -eq "$want" ]] || fail "expected exit $want, got $got: $*"
}

line_of() { # <file> <fixed needle>
  grep -nF -- "$2" "$1" | head -1 | cut -d: -f1
}

d="$tmpd/basic"
mkdir -p "$d/tmp"
ask="$(cd "$d" && bash "$NA" "Record Test")"

# --- AC-001: 最初の回答はテンプレートの Q-001 を穴埋めする（ブロックを増やさない） ---
out="$(bash "$AA" "$ask" \
  --question "保存先は?" --answer "tmp にする" --why "再起動で消えるか決まる" \
  --options "tmp / /tmp" --target "SPEC" --notes "確定済み")"
[[ "$out" == "Q-001" ]] || fail "first write should fill Q-001 (got $out)"
outside="$(outside_comments "$ask")"
[[ "$(printf '%s\n' "$outside" | grep -c '^### Q-001 ')" -eq 1 ]] ||
  fail "Q-001 must appear once outside the comment"
[[ "$(printf '%s\n' "$outside" | grep -c '^### ')" -eq 1 ]] ||
  fail "filling Q-001 must not add a block"
assert_file_contains "$ask" "- なぜ聞くか: 再起動で消えるか決まる" "why is written"
assert_file_contains "$ask" "- 選択肢: tmp / /tmp" "options are written"
assert_file_contains "$ask" "- 回答: tmp にする" "answer is written"
assert_file_contains "$ask" "- 確度: 確定" "answered block is 確定"
assert_file_contains "$ask" "- 反映先: SPEC" "target is written"
assert_file_contains "$ask" "- 備考: 確定済み" "notes are written"
assert_file_contains "$ask" "<!--" "template comment is kept"

# --- AC-002: 埋まったら次の番号を ## わかったこと の前に追加する ---
out="$(bash "$AA" "$ask" --question "期限は?" --answer "来週")"
[[ "$out" == "Q-002" ]] || fail "second write should be Q-002 (got $out)"
outside="$(outside_comments "$ask")"
q1_line="$(printf '%s\n' "$outside" | grep -n '^### Q-001 ' | cut -d: -f1)"
q2_line="$(printf '%s\n' "$outside" | grep -n '^### Q-002 ' | cut -d: -f1)"
found_line="$(printf '%s\n' "$outside" | grep -n '^## わかったこと$' | cut -d: -f1)"
[[ -n "$q1_line" && -n "$q2_line" && -n "$found_line" ]] || fail "Q-001 / Q-002 / ## わかったこと must exist"
[[ "$q1_line" -lt "$q2_line" && "$q2_line" -lt "$found_line" ]] ||
  fail "Q-002 must be inserted after Q-001 and before ## わかったこと"

# --- AC-003: 未回答も記録できるが、--check と --status done が止める ---
out="$(bash "$AA" "$ask" --question "対象は?" --answer "" --why "範囲が決まる")"
[[ "$out" == "Q-003" ]] || fail "third write should be Q-003 (got $out)"
assert_file_contains "$ask" "- 確度: 未回答" "empty answer stays 未回答"
expect_exit 1 bash "$FA" "$ask" --check
check_out="$(bash "$FA" "$ask" --check 2>&1 || true)"
assert_contains "$check_out" "questions: 3" "--check counts all blocks"
assert_contains "$check_out" "answered: 2" "--check counts answered blocks"
assert_contains "$check_out" "unanswered: 1" "--check counts unanswered blocks"
assert_contains "$check_out" "unanswered ids: Q-003" "--check lists the open Q"
expect_exit 1 bash "$FA" "$ask" --status done
assert_file_contains "$ask" "status: in-progress" "refused done must not change status"
[[ "$(count_file "$ask" 'status: ')" -eq 1 ]] || fail "status line must stay unique"

# --- AC-004: abandoned で閉じられ、閉じた記録への追記は拒否される ---
expect_exit 0 bash "$FA" "$ask" --status abandoned
assert_file_contains "$ask" "status: abandoned" "abandoned closes the record"
before="$(cd "$d" && cksum "$ask")"
expect_exit 1 bash "$AA" "$ask" --question "late" --answer "late answer"
[[ "$(cd "$d" && cksum "$ask")" == "$before" ]] || fail "refused append must not touch the file"

# --- AC-005: in-progress で再開でき、空の Q-003 が穴埋めされる ---
expect_exit 0 bash "$FA" "$ask" --status in-progress
assert_file_contains "$ask" "status: in-progress" "in-progress reopens the record"
out="$(bash "$AA" "$ask" --question "対象は?" --answer "差分のみ")"
[[ "$out" == "Q-003" ]] || fail "reopened append should fill Q-003 (got $out)"
expect_exit 0 bash "$FA" "$ask" --check
expect_exit 0 bash "$FA" "$ask" --status done
assert_file_contains "$ask" "status: done" "done closes a fully answered record"

# --- AC-006: 複数行の回答は 1 ブロック内に収まる ---
d="$tmpd/multiline"
mkdir -p "$d/tmp"
ask="$(cd "$d" && bash "$NA" "Multiline")"
headings_before="$(outside_comments "$ask" | grep -c '^## ' || true)"
bash "$AA" "$ask" --question "理由は?" --answer $'1行目\n## 見出しに見える行\n3行目' >/dev/null
headings_after="$(outside_comments "$ask" | grep -c '^## ' || true)"
[[ "$headings_before" == "$headings_after" ]] ||
  fail "a multi-line answer must not add a ## heading (before $headings_before, after $headings_after)"
assert_file_contains "$ask" "  ## 見出しに見える行" "continuation lines are indented"
assert_file_contains "$ask" "- 回答: 1行目" "first answer line stays on the label"

# --- AC-007: 不正な入力はファイルを書かずに拒否する ---
d="$tmpd/reject"
mkdir -p "$d/tmp"
ask="$(cd "$d" && bash "$NA" "Reject")"
expect_exit 2 bash "$AA" "$ask" --answer "no question"
expect_exit 1 bash "$AA" "$ask" --question "   " --answer "x"
expect_exit 1 bash "$AA" "$ask" --question "q" --answer "" --confidence 確定
expect_exit 1 bash "$AA" "$ask" --question "q" --answer "a" --confidence 未回答
expect_exit 1 bash "$AA" "$ask" --question "q" --answer "a" --confidence たぶん
expect_exit 1 bash "$AA" "$d/missing-2026-01-01-x-001-ASK.md" --question "q" --answer "a"
cp "$ask" "$d/2026-01-01-reject-002-SPEC.md"
expect_exit 1 bash "$AA" "$d/2026-01-01-reject-002-SPEC.md" --question "q" --answer "a"
ln -s "$ask" "$d/2026-01-01-reject-003-ASK.md"
expect_exit 1 bash "$AA" "$d/2026-01-01-reject-003-ASK.md" --question "q" --answer "a"
expect_exit 2 bash "$FA" "$ask" --status unknown
expect_exit 2 bash "$FA" "$ask"
expect_exit 1 bash "$FA" "$d/missing-2026-01-01-x-001-ASK.md" --check
[[ "$(outside_comments "$ask" | grep -c '^### Q-' || true)" -eq 1 ]] ||
  fail "rejected input must not add blocks"
outside="$(outside_comments "$ask")"
[[ "$(printf '%s\n' "$outside" | grep -cE '^- 回答: .' || true)" -eq 0 ]] ||
  fail "rejected input must not write an answer"

# --- AC-008: 回答が 1 件も無い記録を done にできない ---
d="$tmpd/empty"
mkdir -p "$d/tmp"
ask="$(cd "$d" && bash "$NA" "Empty")"
expect_exit 1 bash "$FA" "$ask" --status done
assert_file_contains "$ask" "status: in-progress" "empty record must stay open"
expect_exit 0 bash "$FA" "$ask" --status abandoned
assert_file_contains "$ask" "status: abandoned" "empty record can be abandoned"

# --- ready: 実装を待つ記録。done と同じく未回答・質問なしを拒否し、閉じた記録として追記を拒否する ---
d="$tmpd/ready"
mkdir -p "$d/tmp"
ask="$(cd "$d" && bash "$NA" "Ready")"
expect_exit 1 bash "$FA" "$ask" --status ready
assert_file_contains "$ask" "status: in-progress" "ready must be refused without question blocks"
bash "$AA" "$ask" --question "対象は?" --answer "" >/dev/null
expect_exit 1 bash "$FA" "$ask" --status ready
assert_file_contains "$ask" "status: in-progress" "ready must be refused while a Q is unanswered"
err="$(bash "$FA" "$ask" --status ready 2>&1 >/dev/null || true)"
assert_contains "$err" "cannot close with ready: unanswered Q-001" "the refusal names ready and the open Q"
bash "$AA" "$ask" --question "対象は?" --answer "差分のみ" >/dev/null
out="$(bash "$FA" "$ask" --status ready)"
[[ "$out" == "status: ready" ]] || fail "ready prints the new status (got $out)"
assert_file_contains "$ask" "status: ready" "ready closes a fully answered record"
[[ "$(count_file "$ask" 'status: ')" -eq 1 ]] || fail "status line must stay unique after ready"
check_out="$(bash "$FA" "$ask" --check)"
assert_contains "$check_out" "status: ready" "--check reports ready"
before="$(cd "$d" && cksum "$ask")"
expect_exit 1 bash "$AA" "$ask" --question "late" --answer "late answer"
[[ "$(cd "$d" && cksum "$ask")" == "$before" ]] || fail "append to a ready record must not touch the file"
expect_exit 0 bash "$FA" "$ask" --status in-progress
out="$(bash "$AA" "$ask" --question "期限は?" --answer "来週")"
[[ "$out" == "Q-002" ]] || fail "a reopened ready record accepts a new Q (got $out)"
expect_exit 0 bash "$FA" "$ask" --status ready
expect_exit 0 bash "$FA" "$ask" --status done
assert_file_contains "$ask" "status: done" "a ready record can be closed with done"
usage_out="$(bash "$FA" --help 2>&1)"
assert_contains "$usage_out" "in-progress|ready|done|abandoned" "usage lists ready"

echo "test-ask-record: OK"
