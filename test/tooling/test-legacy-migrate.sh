#!/usr/bin/env bash
# 旧形式レポートの移行手順（README 記載）の回帰テスト（AC-007 のサンドボックス自動化）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-legacy-migrate: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

# README の ichy-review 節に載せている移行手順（bash コードブロック）をそのまま抽出する。
# テスト側でコマンドを写経しないので、README を変えたらテストが追随する。
readme_snippet="$(
  awk '
    /^[[:space:]]*(```|~~~)/ {
      if (in_code) {
        in_code = 0
        if (match_block) { printf "%s", buf; exit }
      } else {
        in_code = 1
        buf = ""
        match_block = 0
      }
      next
    }
    in_code {
      buf = buf $0 "\n"
      if ($0 ~ /-REVIEW-\*\.md/) match_block = 1
    }
  ' "$ROOT/README.md"
)"
[[ -n "$readme_snippet" ]] || fail "README migration snippet not found"

# サンドボックスのディレクトリで README のスニペットを実行する（exit code を返す）
run_migration() {
  local d="$1" err="$2"
  (cd "$d" && bash -c "$readme_snippet") 2>"$err"
}

run_migration_with_tmp_dir() {
  local d="$1" err="$2" host="$3"
  (cd "$d" && NEW_REVIEW_TMP_DIR="$host" bash -c "$readme_snippet") 2>"$err"
}

write_report() { # <path> <body>
  cat >"$1" <<EOF
---
status: open
---
### R-001 [high] $2

- 状態: open
EOF
}

legacy_left() { # <dir>
  find "$1" -maxdepth 1 -name '*-REVIEW-*' | wc -l | tr -d ' '
}

# --- (b) 旧形式のみ: 従来どおりリネームされ、内容が変わらない ---
d="$tmpd/legacy-only/.pistack/sessions"
mkdir -p "$d" "$tmpd/expected"
write_report "$d/2025-01-01-REVIEW-alpha-001.md" "legacy alpha"
write_report "$d/2025-01-01-REVIEW-beta-002.md" "legacy beta"
cp "$d/2025-01-01-REVIEW-alpha-001.md" "$tmpd/expected/alpha"
cp "$d/2025-01-01-REVIEW-beta-002.md" "$tmpd/expected/beta"

set +e
run_migration "$tmpd/legacy-only" "$tmpd/legacy-only-err"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "migration of legacy-only dir should exit 0 (got $ec)"
[[ ! -s "$tmpd/legacy-only-err" ]] || fail "legacy-only migration should not warn"

[[ -f "$d/2025-01-01-alpha-001-REVIEW.md" ]] || fail "alpha should be renamed"
[[ -f "$d/2025-01-01-beta-002-REVIEW.md" ]] || fail "beta should be renamed"
cmp -s "$d/2025-01-01-alpha-001-REVIEW.md" "$tmpd/expected/alpha" || fail "alpha content changed"
cmp -s "$d/2025-01-01-beta-002-REVIEW.md" "$tmpd/expected/beta" || fail "beta content changed"
[[ "$(legacy_left "$d")" -eq 0 ]] || fail "legacy filenames should be gone"

# 移行後は既存ツールから見える（旧形式のヒントも出ない）
out="$("$LF" "$d/2025-01-01-alpha-001-REVIEW.md" --all)"
assert_contains "$out" "legacy alpha" "renamed report is readable"
set +e
out="$("$LF" "$d" --all 2>"$tmpd/legacy-only-list-err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "renamed reports should be scanned (got $ec)"
[[ ! -s "$tmpd/legacy-only-list-err" ]] || fail "renamed reports must not produce a legacy hint"

# --- (a) 旧新同名: 新形式を上書きせず、衝突を stderr に出して exit 0 ---
d="$tmpd/collision/.pistack/sessions"
mkdir -p "$d"
write_report "$d/2025-01-02-REVIEW-gamma-001.md" "OLD CONTENT"
write_report "$d/2025-01-02-gamma-001-REVIEW.md" "NEW CONTENT"

set +e
run_migration "$tmpd/collision" "$tmpd/collision-err"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "collision migration should exit 0 (got $ec)"
assert_contains "$(cat "$tmpd/collision-err")" 'skip (exists): 2025-01-02-REVIEW-gamma-001.md -> 2025-01-02-gamma-001-REVIEW.md' "collision should be reported on stderr"
assert_contains "$(cat "$d/2025-01-02-gamma-001-REVIEW.md")" "NEW CONTENT" "new-format report must not be overwritten"
assert_contains "$(cat "$d/2025-01-02-REVIEW-gamma-001.md")" "OLD CONTENT" "colliding legacy report must be left in place"

# --- (c) 移行済みディレクトリ: 何も移行せず、0 件のメッセージを出して exit 0 ---
d="$tmpd/migrated/.pistack/sessions"
mkdir -p "$d"
write_report "$d/2025-01-03-delta-001-REVIEW.md" "delta"
cp "$d/2025-01-03-delta-001-REVIEW.md" "$tmpd/expected/delta"

set +e
run_migration "$tmpd/migrated" "$tmpd/migrated-err"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "already-migrated dir should exit 0 (got $ec)"
assert_contains "$(cat "$tmpd/migrated-err")" "移行対象の旧形式レポートはありません: .pistack/sessions" "already-migrated dir should report nothing to migrate"
cmp -s "$d/2025-01-03-delta-001-REVIEW.md" "$tmpd/expected/delta" || fail "migrated report changed"

# --- (d) 無関係な notes-REVIEW-bar.md: 変更せず、0 件のメッセージを出して exit 0 ---
d="$tmpd/unrelated/.pistack/sessions"
mkdir -p "$d"
echo 'not a report' >"$d/notes-REVIEW-bar.md"
cp "$d/notes-REVIEW-bar.md" "$tmpd/expected/notes"

set +e
run_migration "$tmpd/unrelated" "$tmpd/unrelated-err"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "unrelated file should not fail migration (got $ec)"
assert_contains "$(cat "$tmpd/unrelated-err")" "移行対象の旧形式レポートはありません: .pistack/sessions" "unrelated file should report nothing to migrate"
cmp -s "$d/notes-REVIEW-bar.md" "$tmpd/expected/notes" || fail "unrelated file changed"
[[ -f "$d/notes-REVIEW-bar.md" ]] || fail "unrelated file must survive migration"

mkdir -p "$tmpd/leftover/tmp/pistack" "$tmpd/leftover-host/pistack"
write_report "$tmpd/leftover/tmp/pistack/2025-01-04-REVIEW-epsilon-001.md" "epsilon"
cp "$tmpd/leftover/tmp/pistack/2025-01-04-REVIEW-epsilon-001.md" "$tmpd/expected/epsilon"
write_report "$tmpd/leftover-host/pistack/2025-01-04-REVIEW-zeta-001.md" "zeta"

set +e
run_migration_with_tmp_dir "$tmpd/leftover" "$tmpd/leftover-err" "$tmpd/leftover-host"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "leftover migration should exit 0 (got $ec)"
assert_contains "$(cat "$tmpd/leftover-err")" "移行対象の旧形式レポートはありません: .pistack/sessions" "files left in tmp/pistack are not the migration target"
[[ -f "$tmpd/leftover/tmp/pistack/2025-01-04-REVIEW-epsilon-001.md" ]] || fail "file left in tmp/pistack must not be renamed"
[[ ! -e "$tmpd/leftover/.pistack" ]] || fail "snippet must not create pistack"
[[ -f "$tmpd/leftover-host/pistack/2025-01-04-REVIEW-zeta-001.md" ]] || fail "NEW_REVIEW_TMP_DIR host must not be renamed"
[[ ! -e "$tmpd/leftover-host/pistack/2025-01-04-zeta-001-REVIEW.md" ]] || fail "env host must stay a legacy name"

echo "test-legacy-migrate: OK"
