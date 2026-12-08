#!/usr/bin/env bash
# arena と非同期 dispatch の文書規則（AC-012）。HOSTS の run_in_background と、
# ichy-mode SKILL.md の arena の手順・回帰の打ち切りの順序を確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOSTS="$ROOT/shared/hosts.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"

fail() {
  echo "test-arena-doc: FAIL: $*" >&2
  exit 1
}

has() { # <file> <fixed string> <message>
  grep -qF -- "$2" "$1" || fail "$3"
}

# HOSTS: run_in_background の既定は false。true は arena の候補だけ。pi は使わない。
row="$(grep -F '| `run_in_background` |' "$HOSTS" || true)"
[[ -n "$row" ]] || fail "hosts.md has no run_in_background row"
[[ "$row" == *"使わない（\`dispatch.sh --async\` で並列）"* ]] || fail "pi row should use dispatch.sh --async: $row"
[[ "$row" == *"\`false\`（arena の候補だけ \`true\`）"* ]] || fail "Cursor / Claude should default to false and be true only for arena: $row"
has "$HOSTS" "run_in_background\` は既定 \`false\`" "hosts.md should state the default false"
has "$HOSTS" "例外は arena の候補" "hosts.md should name arena candidates as the only true case"
if grep -qF 'run_in_background` は常に `false`' "$HOSTS"; then
  fail "hosts.md still says run_in_background is always false"
fi
has "$HOSTS" "dispatch-await.sh" "hosts.md should document dispatch-await.sh"
has "$HOSTS" "--async" "hosts.md should document --async"

# ichy-mode: arena の節と手順、回帰の打ち切りとの順序
has "$MODE" "## arena" "ichy-mode SKILL.md needs the arena section"
has "$MODE" "--regression" "ichy-mode SKILL.md should tie arena to --regression"
has "$MODE" "まず「arena」の節の発動条件を見る" "regression stop must check arena first"
has "$MODE" "arena.sh pick-judge" "arena section should name the judge check"
has "$MODE" "arena.sh prepare" "arena section should name prepare"
has "$MODE" "arena.sh fanout" "arena section should name fanout"
has "$MODE" "arena.sh finish" "arena section should name finish (candidates always removed)"
has "$MODE" "partial" "arena result should keep the REVIEW partial"
has "$MODE" "retro も cleanup も起動しない" "arena result must not start retro or cleanup"
has "$HOSTS" "## arena" "hosts.md should have the arena section"
has "$HOSTS" "| cursor |" "hosts.md should have the cursor arena row"
has "$HOSTS" "| claude |" "hosts.md should have the claude row (no arena)"
has "$MODE" 'HOSTS.md` の「arena」の節' "ichy-mode SKILL should point to hosts.md for host rules"

# 同じ周で2回目の arena をしない
has "$MODE" "同じ周で2回目の arena はしない" "arena must run at most once per round"

# hosts.md: 候補の列はホストごと（Cursor は implementer_cursor_pool）。旧記述（pi だけが持つ）は無い
if grep -qF 'プールは pi のホストだけが持つ' "$HOSTS"; then
  fail "hosts.md still says only pi has the pool"
fi
has "$HOSTS" "implementer_cursor_pool" "hosts.md should name the Cursor candidate pool"

# Cursor の手順は HOSTS.md（SKILL.md はホスト語を書かない）。tasks / Task の run_in_background / judge は pick-judge --parent
has "$HOSTS" "### Cursor の arena 手順" "hosts.md should have the Cursor arena procedure"
has "$HOSTS" "arena.sh tasks" "Cursor arena procedure should give the candidate tasks command"
has "$HOSTS" '`run_in_background`: `true`' "Cursor arena procedure should start candidates in the background"
has "$HOSTS" "arena.sh pick-judge --parent" "Cursor arena procedure should pass the parent slug to the judge check"
has "$HOSTS" "arena.sh task judge" "Cursor arena procedure should give the judge task"
has "$HOSTS" "arena.sh task graft" "Cursor arena procedure should give the graft task"
has "$HOSTS" "prepare --cwd <cwd> --parent" "Cursor prepare should pass --parent"
has "$MODE" "status: skipped" "arena section should say what to do when prepare fails"

# Cursor の C3〜C7 の各 Task は prompt の先頭に Read 行を持つ。主作業ツリーの確認は diff のハッシュも比べる
for step in C3 C4 C6 C7; do
  line="$(grep -F -- "- ${step}（" "$HOSTS" || true)"
  [[ -n "$line" ]] || fail "hosts.md has no ${step} line"
  [[ "$line" == *'before anything else.'* ]] || fail "${step} Task prompt should start with the Read line"
done
has "$HOSTS" 'git diff HEAD | sha256sum' "Cursor arena should compare the main worktree diff hash"
has "$HOSTS" "失敗の戻りとは、Task がエラーで終わったとき、または戻りに最終要約が無いとき" "Cursor arena should define a failed Task return"

echo "test-arena-doc: OK"
