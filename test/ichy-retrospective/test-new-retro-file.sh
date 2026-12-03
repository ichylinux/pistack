#!/usr/bin/env bash
# new-retro-file.sh の回帰テスト。
# RETRO の命名・保存先・テンプレート・スキップ / --force・ASK の列挙を検証する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-new-retro-file: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

d="$tmpd/proj"
s="$d/.pistack/sessions"
mkdir -p "$s"
cat >"$s/2025-01-01-demo-001-SPEC.md" <<'EOF'
---
title: "Demo Feature"
status: implemented
---

# SPEC: Demo Feature

## 1. 目的と背景

- 解決する問題: demo
EOF
cat >"$s/2025-01-01-demo-002-REVIEW.md" <<'EOF'
---
status: fixed
---

### R-001 [high] sample

- 状態: fixed
EOF
printf '%s\n' '---' 'status: done' '---' "" '### Q-001' "- 回答: A" >"$s/2025-01-01-demo-003-ASK.md"

out="$("$NR" "$s/2025-01-01-demo-001-SPEC.md" 2>"$tmpd/create.err")"
expected="$d/.pistack/retrospecives/2025-01-01-demo-RETRO.md"
[[ "$out" == "$expected" ]] || fail "stdout should be the RETRO path (got $out)"
[[ -f "$expected" ]] || fail "RETRO file not created"
[[ "$(stat -c '%a' "$d/.pistack/retrospecives")" == "700" ]] || fail "retrospecives should be mode 700"
[[ "$(stat -c '%a' "$expected")" == "600" ]] || fail "RETRO should be mode 600"
[[ ! -s "$tmpd/create.err" ]] || fail "creation should not print to stderr"

body="$(cat "$expected")"
assert_contains "$body" 'title: "Demo Feature"' "frontmatter title comes from the session"
assert_contains "$body" 'slug: "demo"' "frontmatter slug"
assert_contains "$body" 'session_date: 2025-01-01' "frontmatter session date is the lowest NNN file's date"
assert_contains "$body" 'session_id: "demo/2025-01-01/1"' "frontmatter session id is slug/date/lowest NNN"
assert_contains "$body" '# RETRO: Demo Feature' "heading uses the session title"
assert_contains "$body" '## 対象セッション' "session section"
assert_not_contains "$body" '.pistack/sessions' "a RETRO must not reference session files"
assert_not_contains "$body" 'sources:' "a RETRO must not record sources"
assert_not_contains "$body" '-SPEC.md' "a RETRO must not name a SPEC file"
assert_not_contains "$body" '-REVIEW.md' "a RETRO must not name a REVIEW file"
assert_not_contains "$body" '-ASK.md' "a RETRO must not name an ASK file"
assert_contains "$body" '## 決定と理由' "decision section"
assert_contains "$body" '## 学び・教訓' "lesson section"
assert_contains "$body" '## 再利用できるパターン' "reusable pattern section"
assert_contains "$body" '## 想定外だったこと' "surprise section"
assert_contains "$body" '## 次回への申し送り' "handoff section"
assert_contains "$body" '- 背景:' "decision block has background"
assert_contains "$body" '- 決定:' "decision block has the decision"
assert_contains "$body" '- 理由:' "decision block has reasons"
assert_contains "$body" '- 影響:' "decision block has impact"

# --- 既存 RETRO はスキップし、--force で上書きする ---
printf '%s\n' 'MANUAL-EDIT' >>"$expected"
out2="$("$NR" "$s/2025-01-01-demo-002-REVIEW.md" 2>"$tmpd/skip.err")"
[[ "$out2" == "$expected" ]] || fail "skip should still print the path"
grep -qF "skip (exists): $expected" "$tmpd/skip.err" || fail "skip should say skip (exists)"
assert_contains "$(cat "$expected")" 'MANUAL-EDIT' "skip must not overwrite the existing RETRO"

out3="$("$NR" "$s/2025-01-01-demo-002-REVIEW.md" --force 2>"$tmpd/force.err")"
[[ "$out3" == "$expected" ]] || fail "--force should print the path"
assert_not_contains "$(cat "$expected")" 'MANUAL-EDIT' "--force must overwrite the existing RETRO"

# --- 同じ slug でもセッション開始日が違えば別の RETRO になる ---
rm -f "$s/2025-01-01-demo-"*
cat >"$s/2025-02-02-demo-001-SPEC.md" <<'EOF'
---
title: "Demo Feature v2"
status: draft
---
EOF
new_out="$("$NR" "$s/2025-02-02-demo-001-SPEC.md" 2>"$tmpd/second.err")"
new_expected="$d/.pistack/retrospecives/2025-02-02-demo-RETRO.md"
[[ "$new_out" == "$new_expected" ]] || fail "a later session with the same slug should get its own RETRO (got $new_out)"
[[ -f "$expected" ]] || fail "the older RETRO must survive a later session with the same slug"
assert_contains "$(cat "$new_expected")" '# RETRO: Demo Feature v2' "new RETRO uses the new session title"

# --- 引数エラー ---
printf '%s\n' '---' 'status: fixed' '---' >"$s/notes-REVIEW.md"
set +e
"$NR" "$s/notes-REVIEW.md" >/dev/null 2>"$tmpd/bad.err"
ec=$?
set -e
assert_status 1 "$ec" "a non-session name should exit 1"
grep -qF "not a session name" "$tmpd/bad.err" || fail "non-session name message"

set +e
"$NR" "$s/missing-001-SPEC.md" >/dev/null 2>"$tmpd/missing.err"
ec=$?
set -e
assert_status 1 "$ec" "a missing file should exit 1"
grep -qF "not found" "$tmpd/missing.err" || fail "missing file message"

printf '%s\n' '---' 'status: done' '---' >"$s/2025-02-02-demo-009-ASK.md"
set +e
"$NR" "$s/2025-02-02-demo-009-ASK.md" >/dev/null 2>"$tmpd/ask.err"
ec=$?
set -e
assert_status 1 "$ec" "an ASK path should exit 1"
grep -qF "not a session name" "$tmpd/ask.err" || fail "ASK path message"

# --- retrospecives が symlink なら書かない ---
mkdir -p "$tmpd/elsewhere"
rm -rf "$d/.pistack/retrospecives"
ln -s "$tmpd/elsewhere" "$d/.pistack/retrospecives"
set +e
"$NR" "$s/2025-02-02-demo-001-SPEC.md" >/dev/null 2>"$tmpd/sym.err"
ec=$?
set -e
assert_status 1 "$ec" "a symlinked retrospecives should be refused"
grep -qF "refusing symlink" "$tmpd/sym.err" || fail "symlink refusal message"
[[ -z "$(find "$tmpd/elsewhere" -name '*RETRO.md' -print)" ]] ||
  fail "symlink target must not receive a RETRO"

# --- .pistack が symlink なら書かない（実体がリポジトリ外でも） ---
d_pistack="$tmpd/proj-pistack-link"
s_pistack="$tmpd/secret-pistack/sessions"
mkdir -p "$s_pistack" "$d_pistack"
printf '%s\n' '---' 'title: "Leak"' '---' >"$s_pistack/2025-03-03-leak-001-SPEC.md"
ln -s "$tmpd/secret-pistack" "$d_pistack/.pistack"
set +e
"$NR" "$d_pistack/.pistack/sessions/2025-03-03-leak-001-SPEC.md" >/dev/null 2>"$tmpd/pistack-link.err"
ec=$?
set -e
assert_status 1 "$ec" "a symlinked .pistack should be refused"
grep -qF "refusing symlink" "$tmpd/pistack-link.err" || fail "pistack symlink refusal message"
[[ -z "$(find "$tmpd/secret-pistack" -name '*RETRO.md' -print)" ]] ||
  fail "symlinked .pistack target must not receive a RETRO"

# --- .pistack/sessions が symlink なら書かない ---
d_sessions="$tmpd/proj-sessions-link"
s_sessions="$tmpd/secret-sessions/sessions"
mkdir -p "$d_sessions/.pistack" "$s_sessions"
printf '%s\n' '---' 'title: "Leak"' '---' >"$s_sessions/2025-03-04-leak-001-SPEC.md"
ln -s "$s_sessions" "$d_sessions/.pistack/sessions"
set +e
"$NR" "$d_sessions/.pistack/sessions/2025-03-04-leak-001-SPEC.md" >/dev/null 2>"$tmpd/sessions-link.err"
ec=$?
set -e
assert_status 1 "$ec" "a symlinked sessions directory should be refused"
grep -qF "refusing symlink" "$tmpd/sessions-link.err" || fail "sessions symlink refusal message"
[[ -z "$(find "$tmpd/secret-sessions" -name '*RETRO.md' -print)" ]] ||
  fail "symlinked sessions target must not receive a RETRO"

# --- .pistack/sessions の外のパスには書かない ---
d_outside="$tmpd/outside"
s_outside="$d_outside/sessions"
mkdir -p "$s_outside"
printf '%s\n' '---' 'title: "Outside"' '---' >"$s_outside/2025-03-05-out-001-SPEC.md"
set +e
"$NR" "$s_outside/2025-03-05-out-001-SPEC.md" >/dev/null 2>"$tmpd/outside.err"
ec=$?
set -e
assert_status 1 "$ec" "a session outside .pistack/sessions should exit 1"
grep -qF "not under .pistack/sessions" "$tmpd/outside.err" || fail "outside path message"
[[ ! -e "$d_outside/retrospecives" ]] || fail "outside path must not create retrospecives"

# --- 同じ slug・同じ開始日の別セッションは上書きしない ---
d_reuse="$tmpd/proj-reuse"
s_reuse="$d_reuse/.pistack/sessions"
mkdir -p "$s_reuse"
printf '%s\n' '---' 'title: "Reuse"' '---' 'SESSION-A' >"$s_reuse/2025-04-04-reuse-001-SPEC.md"
"$NR" "$s_reuse/2025-04-04-reuse-001-SPEC.md" >/dev/null
retro_reuse="$d_reuse/.pistack/retrospecives/2025-04-04-reuse-RETRO.md"
printf '%s\n' 'MANUAL-A' >>"$retro_reuse"
# セッション A を削除し、同じ日に同じ slug でセッション B を作る（開始点だけが違う）
rm -f "$s_reuse/2025-04-04-reuse-"*
printf '%s\n' '---' 'title: "Reuse"' '---' 'SESSION-B' >"$s_reuse/2025-04-04-reuse-002-SPEC.md"
out_reuse="$("$NR" "$s_reuse/2025-04-04-reuse-002-SPEC.md" 2>"$tmpd/reuse.err")"
[[ "$out_reuse" == "$retro_reuse" ]] || fail "other session skip should still print the path"
grep -qF "skip (other session): $retro_reuse" "$tmpd/reuse.err" || fail "other session should say skip (other session)"
assert_contains "$(cat "$retro_reuse")" 'MANUAL-A' "default skip must not overwrite another session's RETRO"
set +e
"$NR" "$s_reuse/2025-04-04-reuse-002-SPEC.md" --force >/dev/null 2>"$tmpd/reuse-force.err"
ec=$?
set -e
assert_status 1 "$ec" "--force must refuse another session's RETRO"
grep -qF 'refusing to overwrite another session' "$tmpd/reuse-force.err" || fail "other session force refusal message"
assert_contains "$(cat "$retro_reuse")" 'MANUAL-A' "--force must not overwrite another session's RETRO"

# --- 最小 NNN の内容が同じでも、開始点が違えば別セッション ---
d_dup="$tmpd/proj-dup"
s_dup="$d_dup/.pistack/sessions"
mkdir -p "$s_dup"
printf '%s\n' '---' 'status: done' '---' '' 'ASK BODY' >"$s_dup/2025-06-06-dup-001-ASK.md"
printf '%s\n' '---' 'title: "Dup"' '---' 'SPEC A' >"$s_dup/2025-06-06-dup-002-SPEC.md"
"$NR" "$s_dup/2025-06-06-dup-002-SPEC.md" >/dev/null
retro_dup="$d_dup/.pistack/retrospecives/2025-06-06-dup-RETRO.md"
printf '%s\n' 'MANUAL-D' >>"$retro_dup"
# セッション A を削除し、ASK は同一内容のまま開始番号だけ進めたセッション B を作る
rm -f "$s_dup/2025-06-06-dup-"*
printf '%s\n' '---' 'status: done' '---' '' 'ASK BODY' >"$s_dup/2025-06-06-dup-003-ASK.md"
printf '%s\n' '---' 'title: "Dup"' '---' 'SPEC B' >"$s_dup/2025-06-06-dup-004-SPEC.md"
out_dup="$("$NR" "$s_dup/2025-06-06-dup-004-SPEC.md" 2>"$tmpd/dup.err")"
[[ "$out_dup" == "$retro_dup" ]] || fail "same content must still print the RETRO path"
grep -qF "skip (other session): $retro_dup" "$tmpd/dup.err" ||
  fail "an identical lowest NNN file with a different start number is another session"
set +e
"$NR" "$s_dup/2025-06-06-dup-004-SPEC.md" --force >/dev/null 2>"$tmpd/dup-force.err"
ec=$?
set -e
assert_status 1 "$ec" "--force must not overwrite a session that only shares the file content"
assert_contains "$(cat "$retro_dup")" 'MANUAL-D' "the other session's RETRO must stay unchanged"

# --- 同じセッションは、内容を編集してもファイルが増えても --force で上書きできる ---
d_edit="$tmpd/proj-edit"
s_edit="$d_edit/.pistack/sessions"
mkdir -p "$s_edit"
printf '%s\n' '---' 'title: "Edit"' 'status: draft' '---' 'BODY' >"$s_edit/2025-07-07-edit-001-SPEC.md"
"$NR" "$s_edit/2025-07-07-edit-001-SPEC.md" >/dev/null
retro_edit="$d_edit/.pistack/retrospecives/2025-07-07-edit-RETRO.md"
printf '%s\n' 'MANUAL-E' >>"$retro_edit"
# 同一セッションの最小 NNN ファイルを編集し、ファイルも1本増やす
printf '%s\n' '---' 'title: "Edit"' 'status: implemented' '---' 'BODY EDITED' >"$s_edit/2025-07-07-edit-001-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_edit/2025-07-07-edit-002-REVIEW.md"
"$NR" "$s_edit/2025-07-07-edit-001-SPEC.md" --force >/dev/null 2>"$tmpd/edit-force.err"
assert_not_contains "$(cat "$retro_edit")" 'MANUAL-E' "an edited and extended session must still be the same session"
assert_contains "$(cat "$retro_edit")" 'session_id: "edit/2025-07-07/1"' "the session id survives edits and additions"
assert_not_contains "$(cat "$retro_edit")" '.pistack/sessions' "an added file must not be recorded as a path"

# --- 開始点が後から下がっても、同じセッションの RETRO は1本のまま ---
d_lower="$tmpd/proj-lower"
s_lower="$d_lower/.pistack/sessions"
mkdir -p "$s_lower"
printf '%s\n' '---' 'title: "Lower"' '---' 'SPEC' >"$s_lower/2025-08-08-lower-002-SPEC.md"
"$NR" "$s_lower/2025-08-08-lower-002-SPEC.md" >/dev/null
retro_lower="$d_lower/.pistack/retrospecives/2025-08-08-lower-RETRO.md"
printf '%s\n' 'MANUAL-L' >>"$retro_lower"
# 後から小さい番号のファイルを足す（最小 NNN が 2 -> 1 に下がる）
printf '%s\n' '---' 'status: done' '---' '' 'Q-001' >"$s_lower/2025-08-08-lower-001-ASK.md"
out_lower=""
set +e
out_lower="$("$NR" "$s_lower/2025-08-08-lower-002-SPEC.md" --force 2>"$tmpd/lower.err")"
ec=$?
set -e
assert_status 0 "$ec" "a session that gained an earlier NNN must be overwritable with --force"
[[ "$out_lower" == "$retro_lower" ]] || fail "a session that gained an earlier NNN keeps its RETRO (got $out_lower)"
assert_not_contains "$(cat "$retro_lower")" 'MANUAL-L' "an added earlier file must still be the same session"
assert_contains "$(cat "$retro_lower")" 'session_id: "lower/2025-08-08/2"' "the session id must not follow the lowest NNN downwards"
assert_not_contains "$(cat "$retro_lower")" '.pistack/sessions' "an added earlier ASK must not be recorded as a path"

# --- 開始日が後から前にずれても、2本目の RETRO を作らない ---
d_early="$tmpd/proj-early"
s_early="$d_early/.pistack/sessions"
mkdir -p "$s_early"
printf '%s\n' '---' 'title: "Early"' '---' >"$s_early/2025-09-09-early-002-SPEC.md"
"$NR" "$s_early/2025-09-09-early-002-SPEC.md" >/dev/null
retro_early="$d_early/.pistack/retrospecives/2025-09-09-early-RETRO.md"
printf '%s\n' 'MANUAL-Y' >>"$retro_early"
# 開始日が前のファイルを後から足す
printf '%s\n' '---' 'status: done' '---' >"$s_early/2025-08-01-early-001-ASK.md"
out_early=""
set +e
out_early="$("$NR" "$s_early/2025-09-09-early-002-SPEC.md" 2>"$tmpd/early.err")"
ec=$?
set -e
assert_status 0 "$ec" "an earlier start date must not turn the same session into a failure"
[[ "$out_early" == "$retro_early" ]] || fail "an earlier start date must not move the RETRO (got $out_early)"
grep -qF "skip (exists): $retro_early" "$tmpd/early.err" || fail "the same session should say skip (exists)"
[[ "$(find "$d_early/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a session must not get a second RETRO when an earlier date appears"
set +e
"$NR" "$s_early/2025-09-09-early-002-SPEC.md" --force >/dev/null 2>"$tmpd/early-force.err"
ec=$?
set -e
assert_status 0 "$ec" "--force must overwrite the same session after an earlier start date"
assert_not_contains "$(cat "$retro_early")" 'MANUAL-Y' "--force overwrites the same session's RETRO"
assert_contains "$(cat "$retro_early")" 'session_id: "early/2025-09-09/2"' "the recorded session id survives an earlier start date"
assert_contains "$(cat "$retro_early")" 'session_date: 2025-09-09' "the recorded session date survives an earlier start date"

# --- 旧 RETRO（session_id なし）は sources の交差で同一セッションと判定する ---
d_legacy="$tmpd/proj-legacy"
s_legacy="$d_legacy/.pistack/sessions"
mkdir -p "$s_legacy"
printf '%s\n' '---' 'title: "Legacy"' '---' >"$s_legacy/2025-10-10-legacy-001-SPEC.md"
"$NR" "$s_legacy/2025-10-10-legacy-001-SPEC.md" >/dev/null
retro_legacy="$d_legacy/.pistack/retrospecives/2025-10-10-legacy-RETRO.md"
# 旧 RETRO は session_id が無く、sources だけを持つ。新しい RETRO は sources を書かないので、ここで手で置く。
spec_legacy="$(cd "$s_legacy" && pwd)/2025-10-10-legacy-001-SPEC.md"
cat >"$retro_legacy" <<EOF
---
title: "Legacy"
slug: "legacy"
session_date: 2025-10-10
date: 2025-10-10
sources:
  - "$spec_legacy"
status: draft
---
MANUAL-G
EOF
out_legacy=""
set +e
out_legacy="$("$NR" "$s_legacy/2025-10-10-legacy-001-SPEC.md" --force 2>"$tmpd/legacy-force.err")"
ec=$?
set -e
assert_status 0 "$ec" "--force must be allowed on a legacy RETRO of the same session"
[[ "$out_legacy" == "$retro_legacy" ]] || fail "a legacy RETRO must keep its path (got $out_legacy)"
assert_not_contains "$(cat "$retro_legacy")" 'MANUAL-G' "a legacy RETRO whose sources intersect is the same session"
assert_contains "$(cat "$retro_legacy")" 'session_id: "legacy/2025-10-10/1"' "--force writes the session id into a legacy RETRO"
assert_not_contains "$(cat "$retro_legacy")" 'sources:' "rewriting a legacy RETRO must drop sources"
assert_not_contains "$(cat "$retro_legacy")" "$spec_legacy" "rewriting a legacy RETRO must drop the session path"

# --- 旧 RETRO に、より前の日付のファイルを足しても session_id の日付は session_date と一致する ---
d_legacy_move="$tmpd/proj-legacy-move"
s_legacy_move="$d_legacy_move/.pistack/sessions"
mkdir -p "$s_legacy_move"
printf '%s\n' '---' 'title: "LegacyMove"' '---' >"$s_legacy_move/2025-09-09-leg-002-SPEC.md"
"$NR" "$s_legacy_move/2025-09-09-leg-002-SPEC.md" >/dev/null
retro_legacy_move="$d_legacy_move/.pistack/retrospecives/2025-09-09-leg-RETRO.md"
spec_legacy_move="$(cd "$s_legacy_move" && pwd)/2025-09-09-leg-002-SPEC.md"
cat >"$retro_legacy_move" <<EOF
---
title: "LegacyMove"
slug: "leg"
session_date: 2025-09-09
date: 2025-09-09
sources:
  - "$spec_legacy_move"
status: draft
---
EOF
printf '%s\n' '---' 'status: done' '---' >"$s_legacy_move/2025-08-01-leg-001-ASK.md"
out_legacy_move=""
set +e
out_legacy_move="$("$NR" "$s_legacy_move/2025-09-09-leg-002-SPEC.md" --force 2>"$tmpd/legacy-move.err")"
ec=$?
set -e
assert_status 0 "$ec" "--force must rewrite a legacy RETRO after an earlier file appears"
[[ "$out_legacy_move" == "$retro_legacy_move" ]] || fail "a legacy RETRO must keep its path when the start point moves (got $out_legacy_move)"
move_body="$(cat "$retro_legacy_move")"
assert_contains "$move_body" 'session_date: 2025-09-09' "a legacy RETRO keeps the recorded session date"
assert_contains "$move_body" 'session_id: "leg/2025-09-09/2"' "a legacy session id uses the recorded date and that date's lowest NNN"
assert_not_contains "$move_body" 'sources:' "rewriting a moved legacy RETRO must drop sources"
assert_not_contains "$move_body" "$spec_legacy_move" "rewriting a moved legacy RETRO must drop the session path"
[[ "$(find "$d_legacy_move/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "moving the start point of a legacy RETRO must not create a second file"

# --- 記録済みの日付のファイルが残っていない旧 RETRO は、ID と session_date を組で更新する ---
d_legacy_gone="$tmpd/proj-legacy-gone"
s_legacy_gone="$d_legacy_gone/.pistack/sessions"
mkdir -p "$s_legacy_gone"
printf '%s\n' '---' 'title: "LegacyGone"' '---' >"$s_legacy_gone/2025-09-09-gone-002-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_legacy_gone/2025-10-10-gone-003-REVIEW.md"
"$NR" "$s_legacy_gone/2025-09-09-gone-002-SPEC.md" >/dev/null
retro_legacy_gone="$d_legacy_gone/.pistack/retrospecives/2025-09-09-gone-RETRO.md"
gone_dir="$(cd "$s_legacy_gone" && pwd)"
spec_legacy_gone="$gone_dir/2025-09-09-gone-002-SPEC.md"
review_legacy_gone="$gone_dir/2025-10-10-gone-003-REVIEW.md"
cat >"$retro_legacy_gone" <<EOF
---
title: "LegacyGone"
slug: "gone"
session_date: 2025-09-09
date: 2025-09-09
sources:
  - "$spec_legacy_gone"
  - "$review_legacy_gone"
status: draft
---
EOF
rm -f "$s_legacy_gone/2025-09-09-gone-002-SPEC.md"
out_legacy_gone=""
set +e
out_legacy_gone="$("$NR" "$s_legacy_gone/2025-10-10-gone-003-REVIEW.md" --force 2>"$tmpd/legacy-gone.err")"
ec=$?
set -e
assert_status 0 "$ec" "--force must rewrite a legacy RETRO when the recorded date is gone"
[[ "$out_legacy_gone" == "$retro_legacy_gone" ]] || fail "a legacy RETRO keeps its path when the recorded date's file is gone (got $out_legacy_gone)"
gone_body="$(cat "$retro_legacy_gone")"
assert_contains "$gone_body" 'session_date: 2025-10-10' "session_date moves with the id when the recorded date has no file"
assert_contains "$gone_body" 'session_id: "gone/2025-10-10/3"' "the session id uses the remaining file's date and NNN"
assert_not_contains "$gone_body" 'sources:' "rewriting a legacy RETRO must not write the remaining path back"
assert_not_contains "$gone_body" "$review_legacy_gone" "rewriting a legacy RETRO must drop the remaining session path"

# --- 旧 RETRO でも sources が交差しなければ別セッション（上書きしない） ---
d_legacy2="$tmpd/proj-legacy-other"
s_legacy2="$d_legacy2/.pistack/sessions"
mkdir -p "$s_legacy2" "$d_legacy2/.pistack/retrospecives"
printf '%s\n' '---' 'title: "Legacy2"' '---' >"$s_legacy2/2025-11-11-legacy2-001-SPEC.md"
retro_legacy2="$d_legacy2/.pistack/retrospecives/2025-11-11-legacy2-RETRO.md"
cat >"$retro_legacy2" <<'EOF'
---
title: "Legacy2"
session_date: 2025-11-11
fingerprint: "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
sources:
  - "/tmp/elsewhere/2025-11-11-legacy2-001-SPEC.md"
status: draft
---
MANUAL-O
EOF
out_legacy2=""
set +e
out_legacy2="$("$NR" "$s_legacy2/2025-11-11-legacy2-001-SPEC.md" 2>"$tmpd/legacy2.err")"
ec=$?
set -e
assert_status 0 "$ec" "an unrelated legacy RETRO must be skipped, not failed"
[[ "$out_legacy2" == "$retro_legacy2" ]] || fail "an unrelated legacy RETRO should still be reported (got $out_legacy2)"
grep -qF "skip (other session): $retro_legacy2" "$tmpd/legacy2.err" ||
  fail "a legacy RETRO without intersecting sources is another session"
set +e
"$NR" "$s_legacy2/2025-11-11-legacy2-001-SPEC.md" --force >/dev/null 2>"$tmpd/legacy2-force.err"
ec=$?
set -e
assert_status 1 "$ec" "--force must not overwrite a legacy RETRO of another session"
grep -qF 'refusing to overwrite another session' "$tmpd/legacy2-force.err" || fail "legacy other-session refusal message"
assert_contains "$(cat "$retro_legacy2")" 'MANUAL-O' "--force must leave an unrelated legacy RETRO unchanged"

# --- session_id も sources も無い旧 RETRO は別セッション扱い（安全側） ---
d_legacy3="$tmpd/proj-legacy-bare"
s_legacy3="$d_legacy3/.pistack/sessions"
mkdir -p "$s_legacy3" "$d_legacy3/.pistack/retrospecives"
printf '%s\n' '---' 'title: "Legacy3"' '---' >"$s_legacy3/2025-12-12-legacy3-001-SPEC.md"
retro_legacy3="$d_legacy3/.pistack/retrospecives/2025-12-12-legacy3-RETRO.md"
printf '%s\n' '---' 'title: "Legacy3"' 'status: draft' '---' 'MANUAL-B' >"$retro_legacy3"
out_legacy3=""
set +e
out_legacy3="$("$NR" "$s_legacy3/2025-12-12-legacy3-001-SPEC.md" 2>"$tmpd/legacy3.err")"
ec=$?
set -e
assert_status 0 "$ec" "a bare legacy RETRO must be skipped, not failed"
[[ "$out_legacy3" == "$retro_legacy3" ]] || fail "a bare legacy RETRO should still be reported (got $out_legacy3)"
grep -qF "skip (other session): $retro_legacy3" "$tmpd/legacy3.err" ||
  fail "a RETRO without session_id and sources is another session"
set +e
"$NR" "$s_legacy3/2025-12-12-legacy3-001-SPEC.md" --force >/dev/null 2>"$tmpd/legacy3-force.err"
ec=$?
set -e
assert_status 1 "$ec" "--force must not overwrite a RETRO with no provenance"
assert_contains "$(cat "$retro_legacy3")" 'MANUAL-B' "a RETRO with no provenance must stay unchanged"

# --- 開始 SPEC が残ったまま、より小さい NNN の SPEC を足しても同じ RETRO ---
d_lspec="$tmpd/proj-lower-spec"
s_lspec="$d_lspec/.pistack/sessions"
mkdir -p "$s_lspec"
printf '%s\n' '---' 'title: "LowerSpec"' '---' >"$s_lspec/2025-08-08-lspec-002-SPEC.md"
"$NR" "$s_lspec/2025-08-08-lspec-002-SPEC.md" >/dev/null
retro_lspec="$d_lspec/.pistack/retrospecives/2025-08-08-lspec-RETRO.md"
printf '%s\n' 'MANUAL-S' >>"$retro_lspec"
printf '%s\n' '---' 'title: "Earlier"' '---' >"$s_lspec/2025-08-08-lspec-001-SPEC.md"
out_lspec="$("$NR" "$s_lspec/2025-08-08-lspec-002-SPEC.md" 2>"$tmpd/lspec.err")"
[[ "$out_lspec" == "$retro_lspec" ]] || fail "a lower SPEC must keep the same RETRO (got $out_lspec)"
grep -qF "skip (exists): $retro_lspec" "$tmpd/lspec.err" || fail "a lower SPEC is the same session"
assert_contains "$(cat "$retro_lspec")" 'MANUAL-S' "skip must not overwrite when a lower SPEC is added"
"$NR" "$s_lspec/2025-08-08-lspec-002-SPEC.md" --force >/dev/null
body_lspec="$(cat "$retro_lspec")"
assert_not_contains "$body_lspec" 'MANUAL-S' "--force overwrites the same session after a lower SPEC"
assert_contains "$body_lspec" 'session_id: "lspec/2025-08-08/2"' "the session id must not follow a lower SPEC"
assert_not_contains "$body_lspec" '.pistack/sessions' "a lower SPEC must not be recorded as a path"
[[ "$(find "$d_lspec/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a lower SPEC must not create a second RETRO"

# --- より前の日付の SPEC を足しても、開始ファイルが残っていれば RETRO は1本 ---
d_edate="$tmpd/proj-early-spec"
s_edate="$d_edate/.pistack/sessions"
mkdir -p "$s_edate"
printf '%s\n' '---' 'title: "EarlySpec"' '---' >"$s_edate/2025-09-09-edate-002-SPEC.md"
"$NR" "$s_edate/2025-09-09-edate-002-SPEC.md" >/dev/null
retro_edate="$d_edate/.pistack/retrospecives/2025-09-09-edate-RETRO.md"
printf '%s\n' '---' 'title: "EarlierDate"' '---' >"$s_edate/2025-08-01-edate-001-SPEC.md"
out_edate="$("$NR" "$s_edate/2025-08-01-edate-001-SPEC.md" 2>"$tmpd/edate.err")"
[[ "$out_edate" == "$retro_edate" ]] || fail "an earlier SPEC must keep the recorded RETRO (got $out_edate)"
grep -qF "skip (exists): $retro_edate" "$tmpd/edate.err" || fail "an earlier SPEC is the same session"
[[ ! -e "$d_edate/.pistack/retrospecives/2025-08-01-edate-RETRO.md" ]] ||
  fail "an earlier SPEC must not create a second RETRO"
"$NR" "$s_edate/2025-08-01-edate-001-SPEC.md" --force >/dev/null
body_edate="$(cat "$retro_edate")"
assert_contains "$body_edate" 'session_id: "edate/2025-09-09/2"' "the session id must not follow an earlier SPEC"
assert_contains "$body_edate" 'session_date: 2025-09-09' "the session date must not follow an earlier SPEC"
assert_not_contains "$body_edate" '.pistack/sessions' "an earlier SPEC must not be recorded as a path"

# --- 開始 SPEC を消した残りは、ファイル一覧を残さないので別セッション ---
d_sg="$tmpd/proj-start-gone"
s_sg="$d_sg/.pistack/sessions"
mkdir -p "$s_sg"
printf '%s\n' '---' 'title: "StartGone"' '---' >"$s_sg/2025-08-08-sg-001-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_sg/2025-08-08-sg-003-REVIEW.md"
"$NR" "$s_sg/2025-08-08-sg-001-SPEC.md" >/dev/null
retro_sg="$d_sg/.pistack/retrospecives/2025-08-08-sg-RETRO.md"
printf '%s\n' 'MANUAL-SG' >>"$retro_sg"
rm -f "$s_sg/2025-08-08-sg-001-SPEC.md"
out_sg="$("$NR" "$s_sg/2025-08-08-sg-003-REVIEW.md" 2>"$tmpd/sg.err")"
[[ "$out_sg" == "$retro_sg" ]] || fail "a removed start file should still report the RETRO path (got $out_sg)"
grep -qF "skip (other session): $retro_sg" "$tmpd/sg.err" ||
  fail "removing the start file makes the remainder another session"
set +e
"$NR" "$s_sg/2025-08-08-sg-003-REVIEW.md" --force >/dev/null 2>"$tmpd/sg-force.err"
ec=$?
set -e
assert_status 1 "$ec" "--force must not overwrite a RETRO whose start file is gone"
grep -qF 'refusing to overwrite another session' "$tmpd/sg-force.err" || fail "removed start file refusal message"
assert_contains "$(cat "$retro_sg")" 'MANUAL-SG' "the RETRO stays when the start file is gone"

echo "test-new-retro-file: OK"
