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
assert_contains "$body" '理由が書けない決定は D-### にしない' "the template tells the writer to drop reasonless decisions"

# --- 既存 RETRO はスキップし、--force で上書きする ---
printf '%s\n' 'MANUAL-EDIT' >>"$expected"
out2="$("$NR" "$s/2025-01-01-demo-002-REVIEW.md" 2>"$tmpd/skip.err")"
[[ "$out2" == "$expected" ]] || fail "skip should still print the path"
grep -qF "skip (exists): $expected" "$tmpd/skip.err" || fail "skip should say skip (exists)"
assert_contains "$(cat "$expected")" 'MANUAL-EDIT' "skip must not overwrite the existing RETRO"

out3="$("$NR" "$s/2025-01-01-demo-002-REVIEW.md" --force 2>"$tmpd/force.err")"
[[ "$out3" == "$expected" ]] || fail "--force should print the path"
assert_not_contains "$(cat "$expected")" 'MANUAL-EDIT' "--force must overwrite the existing RETRO"

# --- 開始ファイルを消したあとの同 slug は、別の RETRO になる ---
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
grep -qF "an ASK does not start a session when SPEC or REVIEW exists" "$tmpd/ask.err" || fail "ASK path message"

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

# --- 別の日付の SPEC は、その日付を開始日とする別セッションになる ---
# 根拠は「日付が違う」ことではなく、後から足したファイル自身が SPEC であること。
# その日付に SPEC が無い REVIEW は続きであり、ここでは別セッションにしない。
d_early="$tmpd/proj-early"
s_early="$d_early/.pistack/sessions"
mkdir -p "$s_early"
printf '%s\n' '---' 'title: "Early"' '---' >"$s_early/2025-09-09-early-002-SPEC.md"
"$NR" "$s_early/2025-09-09-early-002-SPEC.md" >/dev/null
retro_early="$d_early/.pistack/retrospecives/2025-09-09-early-RETRO.md"
printf '%s\n' 'MANUAL-Y' >>"$retro_early"
# 開始日が前の SPEC（別セッションの開始点）を後から足す
printf '%s\n' '---' 'title: "Earlier"' '---' >"$s_early/2025-08-01-early-001-SPEC.md"
out_early="$("$NR" "$s_early/2025-08-01-early-001-SPEC.md" 2>"$tmpd/early.err")"
retro_early_new="$d_early/.pistack/retrospecives/2025-08-01-early-RETRO.md"
[[ "$out_early" == "$retro_early_new" ]] || fail "an earlier start date is its own record (got $out_early)"
[[ -f "$retro_early_new" ]] || fail "the earlier date should get its own RETRO"
if grep -qF 'skip (' "$tmpd/early.err"; then
  fail "an earlier start date must not be skipped as the same session"
fi
assert_contains "$(cat "$retro_early")" 'MANUAL-Y' "an earlier start date must not touch the later RETRO"
[[ "$(find "$d_early/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 2 ]] ||
  fail "an earlier start date is another record and gets its own file"
body_early_new="$(cat "$retro_early_new")"
assert_contains "$body_early_new" 'title: "Earlier"' "the earlier record uses its own title"
assert_contains "$body_early_new" 'session_date: 2025-08-01' "the earlier record uses its own start date"
assert_contains "$body_early_new" 'session_id: "early/2025-08-01/1"' "the earlier record id uses its own start"
"$NR" "$s_early/2025-08-01-early-001-SPEC.md" --force >/dev/null
assert_contains "$(cat "$retro_early")" 'MANUAL-Y' "--force on the earlier record must not rewrite the later RETRO"
assert_not_contains "$(cat "$retro_early")" 'Earlier' "the later RETRO must not pick up the earlier title"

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

# --- 旧 RETRO の復旧手順: 残っている最小 NNN の日付と NNN を session_id にすると既存に一致する ---
d_rec="$tmpd/proj-recover"
s_rec="$d_rec/.pistack/sessions"
mkdir -p "$s_rec" "$d_rec/.pistack/retrospecives"
printf '%s\n' '---' 'status: fixed' '---' >"$s_rec/2025-01-05-rec-002-REVIEW.md"
retro_rec="$d_rec/.pistack/retrospecives/2025-01-01-rec-RETRO.md"
cat >"$retro_rec" <<EOF
---
title: "Rec"
session_date: 2025-01-05
date: 2025-01-01
session_id: "rec/2025-01-05/2"
status: draft
---
MANUAL-REC
EOF
out_rec="$("$NR" "$s_rec/2025-01-05-rec-002-REVIEW.md" 2>"$tmpd/rec.err")"
[[ "$out_rec" == "$retro_rec" ]] || fail "the recovery id must match the existing RETRO (got $out_rec)"
[[ ! -e "$d_rec/.pistack/retrospecives/2025-01-05-rec-RETRO.md" ]] ||
  fail "the recovery id must not create a second RETRO"
grep -qF "skip (exists): $retro_rec" "$tmpd/rec.err" || fail "the recovery id is the same session"
"$NR" "$s_rec/2025-01-05-rec-002-REVIEW.md" --force >/dev/null
rec_body="$(cat "$retro_rec")"
assert_not_contains "$rec_body" 'MANUAL-REC' "--force rewrites the recovered RETRO"
assert_contains "$rec_body" 'session_id: "rec/2025-01-05/2"' "the recovery id is kept"
assert_contains "$rec_body" 'session_date: 2025-01-05' "the recovery keeps the session date consistent with the id"
[[ "$(find "$d_rec/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "the recovery must not leave a second RETRO"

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
assert_contains "$body_lspec" 'title: "LowerSpec"' "the title stays on the file the session id names"
assert_not_contains "$body_lspec" 'Earlier' "a lower file on the same date does not replace the recorded title"
assert_not_contains "$body_lspec" '.pistack/sessions' "a lower SPEC must not be recorded as a path"
[[ "$(find "$d_lspec/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a lower SPEC must not create a second RETRO"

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

# --- ファイルを残したまま、同じ NNN・別開始日のセッションは別の RETRO ---
d_co="$tmpd/proj-coexist"
s_co="$d_co/.pistack/sessions"
mkdir -p "$s_co"
printf '%s\n' '---' 'title: "Sess A"' '---' >"$s_co/2025-08-01-two-001-SPEC.md"
"$NR" "$s_co/2025-08-01-two-001-SPEC.md" >/dev/null
retro_co_a="$d_co/.pistack/retrospecives/2025-08-01-two-RETRO.md"
printf '%s\n' 'MANUAL-A' >>"$retro_co_a"
printf '%s\n' '---' 'title: "Sess B"' '---' >"$s_co/2025-09-09-two-001-SPEC.md"
out_co="$("$NR" "$s_co/2025-09-09-two-001-SPEC.md" 2>"$tmpd/coexist.err")"
retro_co_b="$d_co/.pistack/retrospecives/2025-09-09-two-RETRO.md"
[[ "$out_co" == "$retro_co_b" ]] || fail "a coexisting later start date should get its own RETRO (got $out_co)"
[[ -f "$retro_co_b" ]] || fail "the later session's RETRO was not created"
assert_contains "$(cat "$retro_co_a")" 'MANUAL-A' "creating the later RETRO must not touch the earlier one"
if grep -qF "skip (exists)" "$tmpd/coexist.err"; then
  fail "a different start date must not skip as the existing RETRO"
fi
[[ "$(find "$d_co/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 2 ]] ||
  fail "coexisting start dates must produce two RETRO files"
"$NR" "$s_co/2025-09-09-two-001-SPEC.md" --force >/dev/null
assert_contains "$(cat "$retro_co_a")" 'MANUAL-A' "--force on the later session must not rewrite the earlier RETRO"
body_co_b="$(cat "$retro_co_b")"
assert_contains "$body_co_b" 'title: "Sess B"' "the later RETRO uses its own title"
assert_contains "$body_co_b" 'session_date: 2025-09-09' "the later RETRO uses its own start date"
assert_contains "$body_co_b" 'session_id: "two/2025-09-09/1"' "the later session id uses its own start"
assert_not_contains "$(cat "$retro_co_a")" 'Sess B' "the earlier RETRO must not pick up the later title"

# --- より小さい NNN がより後の日付にある同居セッションも別の RETRO ---
d_co2="$tmpd/proj-coexist-low"
s_co2="$d_co2/.pistack/sessions"
mkdir -p "$s_co2"
printf '%s\n' '---' 'title: "Sess A2"' '---' >"$s_co2/2025-08-01-two-002-SPEC.md"
"$NR" "$s_co2/2025-08-01-two-002-SPEC.md" >/dev/null
retro_co2_a="$d_co2/.pistack/retrospecives/2025-08-01-two-RETRO.md"
printf '%s\n' 'MANUAL-A2' >>"$retro_co2_a"
printf '%s\n' '---' 'title: "Sess B2"' '---' >"$s_co2/2025-09-09-two-001-SPEC.md"
out_co2="$("$NR" "$s_co2/2025-09-09-two-001-SPEC.md" --force 2>"$tmpd/coexist-low.err")"
retro_co2_b="$d_co2/.pistack/retrospecives/2025-09-09-two-RETRO.md"
[[ "$out_co2" == "$retro_co2_b" ]] || fail "a later session with a lower NNN should get its own RETRO (got $out_co2)"
assert_contains "$(cat "$retro_co2_a")" 'MANUAL-A2' "--force must not rewrite the earlier session"
assert_contains "$(cat "$retro_co2_a")" 'session_id: "two/2025-08-01/2"' "the earlier session id stays put"
assert_contains "$(cat "$retro_co2_a")" 'title: "Sess A2"' "the earlier title stays with its session id"
body_co2_b="$(cat "$retro_co2_b")"
assert_contains "$body_co2_b" 'title: "Sess B2"' "the later RETRO title matches its own session"
assert_contains "$body_co2_b" 'session_date: 2025-09-09' "the later session date matches its start"
assert_contains "$body_co2_b" 'session_id: "two/2025-09-09/1"' "the later session id matches its start"
[[ "$(find "$d_co2/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 2 ]] ||
  fail "a lower NNN on a later date must not be folded into the earlier RETRO"

# --- 同じ NNN の別開始日に、後のセッション側の続き番号が付いても混ぜない ---
d_co3="$tmpd/proj-coexist-cont"
s_co3="$d_co3/.pistack/sessions"
mkdir -p "$s_co3"
printf '%s\n' '---' 'title: "Keep A"' '---' >"$s_co3/2025-08-01-mix-001-SPEC.md"
"$NR" "$s_co3/2025-08-01-mix-001-SPEC.md" >/dev/null
retro_co3_a="$d_co3/.pistack/retrospecives/2025-08-01-mix-RETRO.md"
printf '%s\n' 'MANUAL-MIX' >>"$retro_co3_a"
printf '%s\n' '---' 'title: "Keep B"' '---' >"$s_co3/2025-09-09-mix-001-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_co3/2025-09-09-mix-002-REVIEW.md"
out_co3="$("$NR" "$s_co3/2025-09-09-mix-002-REVIEW.md" 2>"$tmpd/coexist-cont.err")"
retro_co3_b="$d_co3/.pistack/retrospecives/2025-09-09-mix-RETRO.md"
[[ "$out_co3" == "$retro_co3_b" ]] || fail "a later session's higher NNN still belongs to the later start (got $out_co3)"
assert_contains "$(cat "$retro_co3_a")" 'MANUAL-MIX' "the earlier RETRO stays when the later session has a higher NNN"
assert_contains "$(cat "$retro_co3_b")" 'title: "Keep B"' "the later session title comes from its own SPEC"
assert_contains "$(cat "$retro_co3_b")" 'session_id: "mix/2025-09-09/1"' "the later session id is its own start, not the earlier one"

# --- 実運用の採番（後発ほど NNN が大きい）で同居する同 slug は別の RETRO ---
d_mono="$tmpd/proj-mono"
s_mono="$d_mono/.pistack/sessions"
mkdir -p "$s_mono"
printf '%s\n' '---' 'title: "Sess A"' '---' >"$s_mono/2025-08-01-mono-001-SPEC.md"
"$NR" "$s_mono/2025-08-01-mono-001-SPEC.md" >/dev/null
retro_mono_a="$d_mono/.pistack/retrospecives/2025-08-01-mono-RETRO.md"
printf '%s\n' 'MANUAL-A' >>"$retro_mono_a"
# 後発セッションの最初のファイルは max + 1 の NNN になる
printf '%s\n' '---' 'title: "Sess B"' '---' >"$s_mono/2025-09-09-mono-002-SPEC.md"
out_mono="$("$NR" "$s_mono/2025-09-09-mono-002-SPEC.md" 2>"$tmpd/mono.err")"
retro_mono_b="$d_mono/.pistack/retrospecives/2025-09-09-mono-RETRO.md"
[[ "$out_mono" == "$retro_mono_b" ]] || fail "a later session with a higher NNN should get its own RETRO (got $out_mono)"
[[ -f "$retro_mono_b" ]] || fail "the later session's RETRO was not created"
if grep -qF 'skip (' "$tmpd/mono.err"; then
  fail "a later session with a higher NNN must not be skipped as the earlier one"
fi
assert_contains "$(cat "$retro_mono_a")" 'MANUAL-A' "creating the later RETRO must not touch the earlier one"
[[ "$(find "$d_mono/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 2 ]] ||
  fail "coexisting sessions with monotonic NNN must produce two RETRO files"
body_mono_b="$(cat "$retro_mono_b")"
assert_contains "$body_mono_b" 'title: "Sess B"' "the later RETRO uses its own title"
assert_contains "$body_mono_b" 'session_date: 2025-09-09' "the later RETRO uses its own start date"
assert_contains "$body_mono_b" 'session_id: "mono/2025-09-09/2"' "the later session id uses its own start"
assert_not_contains "$body_mono_b" 'MANUAL-A' "the later RETRO must not reuse the earlier body"
"$NR" "$s_mono/2025-09-09-mono-002-SPEC.md" --force >/dev/null
assert_contains "$(cat "$retro_mono_a")" 'MANUAL-A' "--force on the later session must not rewrite the earlier RETRO"
assert_contains "$(cat "$retro_mono_a")" 'title: "Sess A"' "the earlier title stays with its own session"
assert_contains "$(cat "$retro_mono_a")" 'session_id: "mono/2025-08-01/1"' "the earlier session id stays put"
assert_not_contains "$(cat "$retro_mono_a")" 'Sess B' "--force must not fold the later title into the earlier RETRO"

# --- 3 ファイル構成（A=001@08-01、B=002/003@09-09）でも吸収されない ---
d_mono3="$tmpd/proj-mono3"
s_mono3="$d_mono3/.pistack/sessions"
mkdir -p "$s_mono3"
printf '%s\n' '---' 'title: "Keep A"' '---' >"$s_mono3/2025-08-01-mono3-001-SPEC.md"
"$NR" "$s_mono3/2025-08-01-mono3-001-SPEC.md" >/dev/null
retro_mono3_a="$d_mono3/.pistack/retrospecives/2025-08-01-mono3-RETRO.md"
printf '%s\n' 'MANUAL-KEEP' >>"$retro_mono3_a"
printf '%s\n' '---' 'title: "Keep B"' '---' >"$s_mono3/2025-09-09-mono3-002-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_mono3/2025-09-09-mono3-003-REVIEW.md"
out_mono3="$("$NR" "$s_mono3/2025-09-09-mono3-003-REVIEW.md" --force 2>"$tmpd/mono3.err")"
retro_mono3_b="$d_mono3/.pistack/retrospecives/2025-09-09-mono3-RETRO.md"
[[ "$out_mono3" == "$retro_mono3_b" ]] || fail "a later session's continuation is its own record (got $out_mono3)"
assert_contains "$(cat "$retro_mono3_a")" 'MANUAL-KEEP' "the earlier RETRO stays when the later session has two files"
body_mono3_b="$(cat "$retro_mono3_b")"
assert_contains "$body_mono3_b" 'title: "Keep B"' "the later record title comes from its own start date"
assert_contains "$body_mono3_b" 'session_id: "mono3/2025-09-09/2"' "the later session id is its own lowest NNN on that date"

# --- 逆順: A の RETRO が無く B の RETRO だけがあっても、A は B を上書きしない ---
d_rev="$tmpd/proj-rev"
s_rev="$d_rev/.pistack/sessions"
mkdir -p "$s_rev"
printf '%s\n' '---' 'title: "Rev A"' '---' >"$s_rev/2025-08-01-rev-001-SPEC.md"
printf '%s\n' '---' 'title: "Rev B"' '---' >"$s_rev/2025-09-09-rev-002-SPEC.md"
"$NR" "$s_rev/2025-09-09-rev-002-SPEC.md" >/dev/null
retro_rev_b="$d_rev/.pistack/retrospecives/2025-09-09-rev-RETRO.md"
printf '%s\n' 'MANUAL-REV-B' >>"$retro_rev_b"
out_rev="$("$NR" "$s_rev/2025-08-01-rev-001-SPEC.md" --force 2>"$tmpd/rev.err")"
retro_rev_a="$d_rev/.pistack/retrospecives/2025-08-01-rev-RETRO.md"
[[ "$out_rev" == "$retro_rev_a" ]] || fail "an earlier session must get its own RETRO (got $out_rev)"
[[ -f "$retro_rev_a" ]] || fail "the earlier session's RETRO was not created"
assert_contains "$(cat "$retro_rev_b")" 'MANUAL-REV-B' "--force on the earlier session must not rewrite the later RETRO"
assert_contains "$(cat "$retro_rev_b")" 'session_id: "rev/2025-09-09/2"' "the later session id stays put"
body_rev_a="$(cat "$retro_rev_a")"
assert_contains "$body_rev_a" 'title: "Rev A"' "the earlier RETRO uses its own title"
assert_contains "$body_rev_a" 'session_id: "rev/2025-08-01/1"' "the earlier RETRO uses its own start"

# --- 同じ開始日で、より小さい NNN が後から足されたときだけ 1 本のまま ---
d_same="$tmpd/proj-same-date"
s_same="$d_same/.pistack/sessions"
mkdir -p "$s_same"
printf '%s\n' '---' 'title: "Same"' '---' >"$s_same/2025-11-11-same-002-SPEC.md"
"$NR" "$s_same/2025-11-11-same-002-SPEC.md" >/dev/null
retro_same="$d_same/.pistack/retrospecives/2025-11-11-same-RETRO.md"
printf '%s\n' 'MANUAL-SAME' >>"$retro_same"
printf '%s\n' '---' 'title: "Later Lower"' '---' >"$s_same/2025-11-11-same-001-SPEC.md"
out_same="$("$NR" "$s_same/2025-11-11-same-002-SPEC.md" 2>"$tmpd/same.err")"
[[ "$out_same" == "$retro_same" ]] || fail "a lower NNN on the same date keeps the RETRO (got $out_same)"
grep -qF "skip (exists): $retro_same" "$tmpd/same.err" || fail "a lower NNN on the same date is the same session"
assert_contains "$(cat "$retro_same")" 'MANUAL-SAME' "a lower NNN on the same date must not overwrite"
[[ "$(find "$d_same/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a lower NNN on the same date must not create a second RETRO"

# --- REVIEW が開始点で title が無く、同じ日付の SPEC に title がある ---
d_rt="$tmpd/proj-review-title"
s_rt="$d_rt/.pistack/sessions"
mkdir -p "$s_rt"
printf '%s\n' '---' 'status: fixed' '---' >"$s_rt/2025-01-01-r-001-REVIEW.md"
printf '%s\n' '---' 'title: "Real Title"' '---' >"$s_rt/2025-01-01-r-002-SPEC.md"
"$NR" "$s_rt/2025-01-01-r-001-REVIEW.md" >/dev/null
body_rt="$(cat "$d_rt/.pistack/retrospecives/2025-01-01-r-RETRO.md")"
assert_contains "$body_rt" 'title: "Real Title"' "a titled SPEC on the start date supplies the title"
assert_contains "$body_rt" '# RETRO: Real Title' "the heading uses that title"
assert_not_contains "$body_rt" 'title: "r"' "the title must not fall through to the slug when a title exists"
assert_contains "$body_rt" 'session_id: "r/2025-01-01/1"' "the session id still names the untitled REVIEW start"

# --- 複数日の1セッション: SPEC が先の日、REVIEW が後の日。TARGET は後の日 ---
d_span="$tmpd/proj-span"
s_span="$d_span/.pistack/sessions"
mkdir -p "$s_span"
printf '%s\n' '---' 'title: "Multi Day"' 'status: implemented' '---' >"$s_span/2026-12-03-span-002-SPEC.md"
printf '%s\n' '---' 'status: done' '---' >"$s_span/2026-12-03-span-001-ASK.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_span/2026-12-04-span-003-REVIEW.md"
out_span="$("$NR" "$s_span/2026-12-04-span-003-REVIEW.md" 2>"$tmpd/span.err")"
retro_span="$d_span/.pistack/retrospecives/2026-12-03-span-RETRO.md"
[[ "$out_span" == "$retro_span" ]] || fail "a later REVIEW continues the earlier SPEC (got $out_span)"
[[ "$(find "$d_span/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a multi-day session must be one RETRO"
body_span="$(cat "$retro_span")"
assert_contains "$body_span" 'session_date: 2026-12-03' "the session date is the SPEC date"
assert_contains "$body_span" 'session_id: "span/2026-12-03/2"' "the session id uses the SPEC date and its NNN"
assert_contains "$body_span" 'title: "Multi Day"' "the title comes from the SPEC"
assert_not_contains "$body_span" 'title: "span"' "the title must not fall through to the slug"
out_span_spec="$("$NR" "$s_span/2026-12-03-span-002-SPEC.md" 2>"$tmpd/span-spec.err")"
[[ "$out_span_spec" == "$retro_span" ]] || fail "targeting the SPEC keeps the same RETRO (got $out_span_spec)"
grep -qF "skip (exists): $retro_span" "$tmpd/span-spec.err" || fail "the SPEC target is the same session"
"$NR" "$s_span/2026-12-04-span-003-REVIEW.md" --force >/dev/null
[[ "$(find "$d_span/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "--force on a multi-day session must stay one RETRO"
body_span_force="$(cat "$retro_span")"
assert_contains "$body_span_force" 'session_date: 2026-12-03' "--force keeps the SPEC date"
assert_contains "$body_span_force" 'session_id: "span/2026-12-03/2"' "--force keeps the session id"
assert_contains "$body_span_force" 'title: "Multi Day"' "--force keeps the SPEC title"

# --- 旧 RETRO: 記録済み日付に SPEC が残り、対象が別日付でも ID と title を移さない ---
d_legspan="$tmpd/proj-legspan"
s_legspan="$d_legspan/.pistack/sessions"
mkdir -p "$s_legspan" "$d_legspan/.pistack/retrospecives"
printf '%s\n' '---' 'title: "Kept Title"' 'status: implemented' '---' >"$s_legspan/2025-01-01-leg-001-SPEC.md"
printf '%s\n' '---' 'status: fixed' '---' >"$s_legspan/2025-01-05-leg-002-REVIEW.md"
leg_dir="$(cd "$s_legspan" && pwd)"
retro_legspan="$d_legspan/.pistack/retrospecives/2025-01-01-leg-RETRO.md"
cat >"$retro_legspan" <<EOF
---
title: "Kept Title"
slug: "leg"
session_date: 2025-01-01
date: 2025-01-01
sources:
  - "$leg_dir/2025-01-01-leg-001-SPEC.md"
  - "$leg_dir/2025-01-05-leg-002-REVIEW.md"
status: draft
---
MANUAL-LEG
EOF
out_legspan="$("$NR" "$s_legspan/2025-01-05-leg-002-REVIEW.md" --force 2>"$tmpd/legspan.err")"
[[ "$out_legspan" == "$retro_legspan" ]] || fail "legacy recovery keeps the recorded path (got $out_legspan)"
[[ "$(find "$d_legspan/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "legacy recovery must stay one RETRO"
body_legspan="$(cat "$retro_legspan")"
assert_not_contains "$body_legspan" 'MANUAL-LEG' "--force rewrites the legacy RETRO"
assert_contains "$body_legspan" 'session_date: 2025-01-01' "recorded session_date stays when that date still has a file"
assert_contains "$body_legspan" 'session_id: "leg/2025-01-01/1"' "session id uses the recorded date and that date's lowest NNN"
assert_contains "$body_legspan" 'title: "Kept Title"' "title comes from the SPEC on the recorded date"
assert_not_contains "$body_legspan" 'title: "leg"' "title must not fall through to the slug"
assert_not_contains "$body_legspan" 'sources:' "rewriting a legacy RETRO must drop sources"

# --- ASK だけのセッション: 最古の ASK 日付と最小 NNN で RETRO を作る ---
d_ask="$tmpd/proj-ask-only"
s_ask="$d_ask/.pistack/sessions"
mkdir -p "$s_ask"
printf '%s\n' '---' 'title: "Ask Only"' 'status: done' '---' >"$s_ask/2025-09-09-askonly-002-ASK.md"
printf '%s\n' '---' 'title: "Ask First"' 'status: done' '---' >"$s_ask/2025-09-09-askonly-001-ASK.md"
printf '%s\n' '---' 'title: "Ask Later"' 'status: done' '---' >"$s_ask/2025-09-10-askonly-003-ASK.md"
out_ask="$("$NR" "$s_ask/2025-09-10-askonly-003-ASK.md" 2>"$tmpd/askonly.err")"
retro_ask="$d_ask/.pistack/retrospecives/2025-09-09-askonly-RETRO.md"
[[ "$out_ask" == "$retro_ask" ]] || fail "ASK-only RETRO should use the earliest ASK date (got $out_ask)"
body_ask="$(cat "$retro_ask")"
assert_contains "$body_ask" 'session_date: 2025-09-09' "ASK-only session date"
assert_contains "$body_ask" 'session_id: "askonly/2025-09-09/1"' "ASK-only session id uses the lowest ASK NNN"
assert_contains "$body_ask" 'title: "Ask First"' "ASK-only title comes from the start ASK"
assert_not_contains "$body_ask" '2025-09-10-askonly-003-ASK.md' "ASK-only RETRO must not reference session files"
out_ask2="$("$NR" "$s_ask/2025-09-09-askonly-001-ASK.md" 2>"$tmpd/askonly2.err")"
[[ "$out_ask2" == "$retro_ask" ]] || fail "the start ASK should resolve to the same RETRO"
grep -qF "skip (exists): $retro_ask" "$tmpd/askonly2.err" || fail "the start ASK is the same ASK-only session"
# SPEC が同居する slug の ASK は開始ファイルにしない
printf '%s\n' '---' 'status: implemented' '---' >"$s_ask/2025-09-11-askonly-004-SPEC.md"
set +e
"$NR" "$s_ask/2025-09-10-askonly-003-ASK.md" >/dev/null 2>"$tmpd/askonly3.err"
ec=$?
set -e
assert_status 1 "$ec" "an ASK must not start a session when a SPEC exists"
grep -qF "does not start a session" "$tmpd/askonly3.err" || fail "ASK with SPEC message"

echo "test-new-retro-file: OK"
