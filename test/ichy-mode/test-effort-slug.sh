#!/usr/bin/env bash
# effort-slug.sh の契約テスト。実モデルは呼ばない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-mode/scripts/effort-slug.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-effort-slug: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

run() {
  set +e
  bash "$S" "$@" >"$tmpd/out" 2>"$tmpd/err"
  ec=$?
  set -e
}

assert_line() { # <expected> <msg>
  printf '%s\n' "$1" >"$tmpd/want"
  cmp -s "$tmpd/want" "$tmpd/out" || fail "$2 (got: $(cat "$tmpd/out"))"
}

assert_empty_out() { # <msg>
  [[ ! -s "$tmpd/out" ]] || fail "$1 (stdout: $(cat "$tmpd/out"))"
}

# --- AC-001: rewrite the effort token, keep the same slug when unchanged ---
run --slug claude-opus-5-5-xhigh --effort low
assert_status 0 "$ec" "xhigh to low exits 0"
assert_line "claude-opus-5-5-low" "xhigh to low"

run --slug claude-opus-5-5-xhigh-fast --effort high
assert_status 0 "$ec" "fast slug to high exits 0"
assert_line "claude-opus-5-5-high-fast" "fast slug keeps fast"

run --slug cursor-grok-4.6-xhigh --effort medium
assert_status 0 "$ec" "grok slug to medium exits 0"
assert_line "cursor-grok-4.6-medium" "grok slug effort token"

run --slug claude-opus-5-5-xhigh --effort xhigh
assert_status 0 "$ec" "same effort exits 0"
assert_line "claude-opus-5-5-xhigh" "same effort returns the original slug"

run --slug claude-opus-5-5-xhigh-fast --effort xhigh
assert_status 0 "$ec" "same effort on a fast slug exits 0"
assert_line "claude-opus-5-5-xhigh-fast" "same effort keeps the original fast slug"

run --effort low --slug claude-opus-5-5-xhigh
assert_status 0 "$ec" "flag order exits 0"
assert_line "claude-opus-5-5-low" "flag order rewrites the same way"

# --- AC-002: no effort suffix, and --show ---------------------------------
for bare in composer-2.5 composer-2.5-fast inherit; do
  for level in off none minimal low medium high xhigh max; do
    run --slug "$bare" --effort "$level"
    assert_status 2 "$ec" "$bare with $level exits 2"
    assert_empty_out "$bare with $level prints no slug"
  done
  run --show --slug "$bare"
  assert_status 2 "$ec" "--show $bare exits 2"
  assert_empty_out "--show $bare prints no token"
done

run --show --slug claude-opus-5-5-xhigh
assert_status 0 "$ec" "--show xhigh exits 0"
assert_line "xhigh" "--show prints the effort token"

run --show --slug claude-opus-5-5-xhigh-fast
assert_status 0 "$ec" "--show fast slug exits 0"
assert_line "xhigh" "--show reads the token before fast"

run --slug cursor-grok-4.6-medium --show
assert_status 0 "$ec" "--show after --slug exits 0"
assert_line "medium" "--show medium token"

# --- AC-003: bad levels, bad arguments, the eight words -------------------
for bad in fast loud inherit ""; do
  run --slug claude-opus-5-5-xhigh --effort "$bad"
  assert_status 2 "$ec" "level '$bad' exits 2"
  assert_empty_out "level '$bad' prints no slug"
done

for joined in \
  "low medium" \
  "high xhigh" \
  "off none minimal low medium high xhigh max"
do
  run --slug model-xhigh --effort "$joined"
  assert_status 2 "$ec" "joined level '$joined' exits 2"
  assert_empty_out "joined level '$joined' prints no slug"
done

run --slug claude-opus-5-5-xhigh
assert_status 2 "$ec" "missing --effort exits 2"
assert_empty_out "missing --effort prints no slug"

run --effort low
assert_status 2 "$ec" "missing --slug exits 2"
assert_empty_out "missing --slug prints no slug"

run --slug
assert_status 2 "$ec" "--slug without a value exits 2"
assert_empty_out "--slug without a value prints no slug"

run --effort
assert_status 2 "$ec" "--effort without a value exits 2"
assert_empty_out "--effort without a value prints no slug"

run --bogus
assert_status 2 "$ec" "unknown flag exits 2"
assert_empty_out "unknown flag prints no slug"

run --slug=claude-opus-5-5-xhigh --effort low
assert_status 2 "$ec" "equals form exits 2"
assert_empty_out "equals form prints no slug"

run --show --slug claude-opus-5-5-xhigh --effort low
assert_status 2 "$ec" "--show with --effort exits 2"
assert_empty_out "--show with --effort prints no slug"

run --slug $'claude-opus-5-5-xhigh\n' --effort low
assert_status 2 "$ec" "newline in slug exits 2"
assert_empty_out "newline in slug prints no slug"

run --slug xhigh-composer-2.5 --effort low
assert_status 2 "$ec" "effort token not at the suffix exits 2"
assert_empty_out "effort token not at the suffix prints no slug"

for level in off none minimal low medium high xhigh max; do
  run --slug model-xhigh --effort "$level"
  assert_status 0 "$ec" "model-xhigh to $level exits 0"
  assert_line "model-$level" "model-xhigh to $level"
done

run --slug model-high --effort xhigh
assert_status 0 "$ec" "high to xhigh exits 0"
assert_line "model-xhigh" "high is not a prefix of xhigh"

run --slug model-xhigh --effort high
assert_status 0 "$ec" "xhigh to high exits 0"
assert_line "model-high" "xhigh is replaced as a whole token"

# --- AC-004: the parent procedure, without the passing mechanism ----------
skill_doc="$ROOT/skills/ichy-mode/SKILL.md"
skill_body="$(cat "$skill_doc")"
for needle in \
  '`spec` / `execute` / `review` / `fix` / `retro` / `cleanup` だけ' \
  'ロール名だけではエフォートを決めない' \
  '設定に保存しない' \
  '明らかに軽いサブエージェントは下げる' \
  'そのモデルの段の範囲で上げる' \
  '判断が付かないときは開始時エフォート' \
  '段数の表は作らない' \
  'ドライランだけの cleanup' \
  '箇所が明らかな小さい fix' \
  '差分が小さい再レビュー' \
  '短いセッションの retro' \
  '新規の仕様と実装' \
  '広い差分のレビュー' \
  '同じ指摘が残った再修正' \
  'ハーネス差分とスクリプトとテストにまたがる変更' \
  'off` / `none` / `minimal` / `low` / `medium` / `high` / `xhigh` / `max`' \
  'off` と `none` は親が選ばない' \
  '上限は `models.conf` の `max_effort`（未設定は `high`）' \
  '上限より上の段は選ばない' \
  '族を推測して名前を作らず' \
  'そのまま起動する' \
  '末尾の `fast` はエフォートではない' \
  'エフォートは `fast` の直前のトークン' \
  'fast` は残す' \
  '族と provider は変えない' \
  'models.conf` は書き換えない' \
  '一覧の値ではなく、その起動に実際に渡した値'
do
  assert_contains "$skill_body" "$needle" "SKILL mentions: $needle"
done
for banned in \
  'effort-slug.sh' \
  'ICHY_MODE_THINKING' \
  'ICHY_MODE_CURSOR_MODEL' \
  'ICHY_MODE_CLAUDE_MODEL' \
  'dispatch.sh'
do
  assert_not_contains "$skill_body" "$banned" "SKILL must not name the passing mechanism: $banned"
done

# --- AC-005: hosts passing rules, pinned lines, setup and dispatch --------
hosts_doc="$ROOT/shared/hosts.md"
model_section="$(awk '
  $0 == "## モデル解決の優先順" { f = 1; next }
  f && /^## / { exit }
  f { print }
' "$hosts_doc")"
[[ -n "$model_section" ]] || fail "missing the model section"
assert_contains "$model_section" \
  '`dispatch.sh` は `models.conf` からモデルもエフォートも解決しない' \
  "model section says no model or effort is resolved from the config"

effort_section="$(awk '
  $0 == "## サブエージェント起動時のエフォート" { f = 1; next }
  f && /^## / { exit }
  f { print }
' "$hosts_doc")"
[[ -n "$effort_section" ]] || fail "missing the child-effort section"
for needle in \
  'ICHY_MODE_THINKING' \
  '命令の前置' \
  'export しない' \
  '優先順は、明示 env > 開始時エフォート > 親の `PI_REASONING_LEVEL` である' \
  '`off` / `none` なら段を渡さない（実行中に変わった `PI_REASONING_LEVEL` も渡さない）' \
  '親の `PI_REASONING_LEVEL` を使うのは、開始時エフォートが記録されていないときだけである' \
  '選んだ値も開始時エフォートも親の値も無いときは thinking を足さない' \
  'effort-slug.sh' \
  '難易度の判断はスクリプトがしない' \
  'ICHY_MODE_CURSOR_MODEL' \
  'ICHY_MODE_CLAUDE_MODEL' \
  'も基の slug' \
  '接尾辞が無ければ、族を推測して slug を作らず、そのまま起動する' \
  'fast` は残す' \
  'その起動に実際に渡した値' \
  'effort を別に足さない'
do
  assert_contains "$effort_section" "$needle" "hosts effort section mentions: $needle"
done

# 行番号は文書の追記で動くので、内容で確かめる。
grep -qF '.pistack/sessions/' "$hosts_doc" || fail "hosts.md should still name .pistack/sessions/"
grep -qF 'tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md' "$hosts_doc" ||
  fail "hosts.md should keep the historical citation"

setup_doc="$ROOT/skills/ichy-setup/SKILL.md"
assert_not_contains "$(cat "$setup_doc")" "effort-slug.sh" "setup skill does not gain the launch override"
assert_contains "$(cat "$ROOT/skills/ichy-mode/SKILL.md")" 'max_effort' "AC-017: ichy-mode SKILL names max_effort"
assert_contains "$(cat "$ROOT/shared/hosts.md")" 'get max_effort' "AC-017: hosts.md names get max_effort"
assert_contains "$(cat "$setup_doc")" 'max_effort' "AC-017: ichy-setup SKILL names max_effort"

dispatch_doc="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
dispatch_body="$(cat "$dispatch_doc")"
assert_contains "$dispatch_body" \
  'precedence: explicit ICHY_MODE_* > inherited PI_*' \
  "dispatch precedence comment remains"
assert_contains "$dispatch_body" "PI_REASONING_LEVEL" "dispatch still names the parent effort"

echo "test-effort-slug: OK"
