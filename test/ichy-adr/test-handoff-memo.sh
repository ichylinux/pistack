#!/usr/bin/env bash
# 申し送りをタスクメモへ移してから RETRO を消す流れの契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-adr/scripts"
ASK="$ROOT/skills/ichy-ask/scripts"
LIST="$ROOT/skills/ichy-cleanup/scripts/list-in-progress-asks.sh"
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
unset ASK_DIR SPEC_DIR REVIEW_DIR

fail() {
  echo "test-handoff-memo: FAIL: $*" >&2
  exit 1
}

retros="$tmp/.pistack/retrospecives"
sessions="$tmp/.pistack/sessions"
docs="$tmp/.pistack/adr"
mkdir -p "$retros"
cd "$tmp"

write_retro() { # <slug> <handoff body>
  printf -- '---\ntitle: "t"\nslug: "%s"\n---\n\n## 決定と理由\n\n### D-001 d\n\n- 背景: b\n- 決定: d\n- 理由: r\n- 影響: i\n\n## 次回への申し送り\n\n%s\n' \
    "$1" "$2" >"$retros/2026-12-04-$1-RETRO.md"
}
memo() { # <title> <--source ...>
  local title="$1"
  shift
  bash "$S/new-handoff-memo.sh" --title "$title" --work 'fix a\b & "c"' \
    --background 'left over' --state 'src/x.sh:3 still fails' "$@"
}
run() {
  rc=0
  out="$("$@" 2>"$tmp/err")" || rc=$?
}
count() {
  find "$sessions" -type f 2>/dev/null | wc -l | tr -d '[:space:]'
}

a="$retros/2026-12-04-alpha-RETRO.md"
b="$retros/2026-12-04-beta-RETRO.md"
write_retro alpha "$(printf -- '- broken `a\\b`\n- 実機は未確認')"
write_retro beta '- same breakage'

# 扱いが決まる前は、パス指定でも引数なしでも消えない
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$a"
[[ "$rc" -eq 1 && -f "$a" ]] || fail "unsettled RETRO was deleted"
grep -q 'handoff item not settled: H-001' "$tmp/err" || fail "unsettled message"
bash "$S/apply-adr.sh" --docs "$docs" --genre g --new-genre --title g --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i --source 'beta D-001' >/dev/null
run bash "$S/delete-retro.sh" --docs "$docs"
[[ "$rc" -eq 1 && -f "$a" && -f "$b" ]] || fail "pathless run deleted an unsettled RETRO"

# 入力の誤りではファイルが増えない
run memo 'x' --source "$a" H-009
[[ "$rc" -eq 1 && "$(count)" -eq 0 ]] || fail "an unknown item should create nothing"
run bash "$S/new-handoff-memo.sh" --title x --work w --background b --source "$a" H-001
[[ "$rc" -eq 2 && "$(count)" -eq 0 ]] || fail "a missing field should exit 2"

# 2つの RETRO の同じ作業を1つのメモにする
run memo '壊れた a を直す' --source "$a" H-001 --source "$b" H-001
[[ "$rc" -eq 0 && -f "$out" ]] || fail "memo was not created: $(cat "$tmp/err")"
m="$out"
[[ "$m" == "$sessions/"*-001-ASK.md && "$(count)" -eq 1 ]] || fail "memo path: $m"
for want in 'status: in-progress' '- 作業: fix a\b & "c"' '- 背景: left over' \
  '- 申し送り元: 2026-12-04-alpha H-001 broken `a\b`' '- 申し送り元: 2026-12-04-beta H-001 same breakage'; do
  grep -qxF -- "$want" "$m" || fail "memo is missing: $want"
done
grep -qF 'src/x.sh:3 still fails' "$m" || fail "memo is missing the state"
if grep -qF -e 'RETRO.md' -e '参照した根拠' "$m"; then
  fail "memo refers to the RETRO file or keeps template text"
fi
listed="$(bash "$LIST")"
[[ "$listed" == *"壊れた a を直す"*"$m" ]] || fail "memo is not listed: $listed"
run bash "$ASK/finalize-ask.sh" "$m" --check
[[ "$rc" -eq 1 && "$out" == *'unanswered: 1'* && "$out" == *'questions: 1'* ]] || fail "memo should hold one open question: $out"
[[ "$(bash "$S/parse-handoff.sh" "$a" | cut -f 1,2)" == "$(printf 'H-001\t%s\nH-002\t-' "$m")" ]] || fail "alpha is not marked as moved"
[[ "$(bash "$S/parse-handoff.sh" "$b" | cut -f 2)" == "$m" ]] || fail "beta is not marked as moved"

# 題名の衝突: 40文字で切れて同じ slug、既存の SPEC と同じ slug
long="$(printf 'x%.0s' 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 35 36 37 38 39 40)"
memo "${long}-one" --source "$a" H-001 >/dev/null
printf -- '---\nslug: "taken"\n---\n' >"$sessions/2026-12-01-taken-001-SPEC.md"
before="$(count)"
for title in "${long}-two" taken; do
  run memo "$title" --source "$a" H-001
  [[ "$rc" -eq 1 && "$(count)" -eq "$before" ]] || fail "a used slug should create nothing: $title"
  grep -q 'slug already used' "$tmp/err" || fail "slug message: $title"
done

# --dropped の検査と、全項目が決まったあとの削除（決定はすべて --skipped）
run bash "$S/delete-retro.sh" --docs "$docs" --dropped H-002
[[ "$rc" -eq 2 ]] || fail "--dropped without a path should exit 2"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 --dropped D-002 "$a"
[[ "$rc" -eq 2 ]] || fail "a malformed dropped id should exit 2"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 --dropped 'H-002 H-009' "$a"
[[ "$rc" -eq 1 && -f "$a" ]] || fail "an unknown dropped id should keep the RETRO"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$a"
[[ "$rc" -eq 1 && -f "$a" ]] || fail "one unsettled item should keep the RETRO"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 --dropped H-002 "$a"
[[ "$rc" -eq 0 && ! -e "$a" ]] || fail "a settled RETRO should be deleted: $(cat "$tmp/err")"
run bash "$S/delete-retro.sh" --docs "$docs"
[[ "$rc" -eq 0 && ! -e "$b" ]] || fail "pathless run should delete the settled RETRO"

# 同じ名前で作り直した RETRO は、番号が同じでも古いメモでは消えない
write_retro alpha '- another problem'
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$a"
[[ "$rc" -eq 1 && -f "$a" ]] || fail "an old memo settled a new item"

# 閉じていないコメントでは消えない。申し送りの無い RETRO は従来どおり消える
write_retro gamma "$(printf '<!-- open\n- hidden')"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$retros/2026-12-04-gamma-RETRO.md"
[[ "$rc" -eq 1 && -f "$retros/2026-12-04-gamma-RETRO.md" ]] || fail "unreadable handoff should keep the RETRO"
write_retro delta '- '
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$retros/2026-12-04-delta-RETRO.md"
[[ "$rc" -eq 0 && ! -e "$retros/2026-12-04-delta-RETRO.md" ]] || fail "a RETRO without handoff should be deleted"

# 見出しだけの項目も扱いを決めるまで消えない。読めない見出しの RETRO は消えない
e="$retros/2026-12-04-epsilon-RETRO.md"
write_retro epsilon '### 未対応: X のテストが無い'
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$e"
[[ "$rc" -eq 1 && -f "$e" ]] || fail "a heading-only item was lost"
grep -q 'handoff item not settled: H-001' "$tmp/err" || fail "heading-only message"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 --dropped H-001 "$e"
[[ "$rc" -eq 0 && ! -e "$e" ]] || fail "a dropped heading-only item should not keep the RETRO"
write_retro epsilon "$(printf -- '- \n\n## 次回への申し送り（追記）\n\n- lost')"
run bash "$S/delete-retro.sh" --docs "$docs" --skipped D-001 "$e"
[[ "$rc" -eq 1 && -f "$e" ]] || fail "an unexpected handoff heading should keep the RETRO"

# 「行わない」と答えて打ち切ったメモは、一覧に残らない
grep -qF '/ 行わない' "$m" || fail "memo does not offer to decline"
grep -qF '/ 別のタスクを選び直す' "$m" || fail "memo does not offer to pick another task"
bash "$ASK/append-ask-answer.sh" "$m" --question '前提の「作業」に書いた範囲で進めてよいか' --answer '行わない' >/dev/null || fail "cannot record the refusal"
bash "$ASK/finalize-ask.sh" "$m" --status abandoned >/dev/null || fail "cannot close a declined memo"
listed="$(bash "$LIST" || true)"
[[ "$listed" != *"$m"* ]] || fail "a declined memo is still listed"

# 「別のタスクを選び直す」は打ち切らず、メモを in-progress のまま一覧に残す
m2="$(memo '選び直すメモ' --source "$a" H-001)"
grep -qxF -- 'status: in-progress' "$m2" || fail "a new memo should be in-progress"
listed="$(bash "$LIST")"
[[ "$listed" == *"$m2"* ]] || fail "a re-pick memo should stay listed"

echo "test-handoff-memo: OK"
