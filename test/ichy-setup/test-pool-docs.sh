#!/usr/bin/env bash
# プール（候補の列）の規則が、ichy-setup / ichy-mode / ホスト差分の文書に書かれていることを確認する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SETUP="$ROOT/skills/ichy-setup/SKILL.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"

fail() {
  echo "test-pool-docs: FAIL: $*" >&2
  exit 1
}

has() { # <file> <fixed string> <msg>
  grep -qF -- "$2" "$1" || fail "$3 (missing in ${1#"$ROOT"/}: $2)"
}

# AC-010: ichy-setup の手順3（複数選択）・手順5（プール / 単一値）・スクリプト表
has "$SETUP" '回答は1件以上の候補を選べる' "ichy-setup asks for several candidates per role"
has "$SETUP" '候補を2件以上選んだら、プール（列）として書く' "ichy-setup writes a pool for two or more candidates"
has "$SETUP" '1件なら単一値として書き、同じロールのプールを空にする' "ichy-setup writes a single value for one candidate"
has "$SETUP" '--<プールのフラグ> "<要素>, <要素>"' "ichy-setup writes pools through the host's pool flag"
has "$SETUP" "[--cursor-pool LIST]" "ichy-setup's script table names --cursor-pool"
has "$SETUP" '[--claude-pool LIST]' "ichy-setup's script table names --claude-pool"
has "$SETUP" '`cursor_pool` / `claude_pool`' "ichy-setup names the slug pool fields"
# 親継承は --inherit と、同じロールのプールを空にする指定を別々に書く
has "$SETUP" '親継承` を選んだら' "ichy-setup handles the inherit answer"
has "$SETUP" 'set <role> --<プールのフラグ> ""' "ichy-setup clears the pool when the role inherits"
has "$SETUP" '`--inherit` とプールのフラグは1回に併記できない' "ichy-setup runs --inherit and the pool clear separately"
# pdm は単一選択
has "$SETUP" '`pdm` は単一選択' "ichy-setup keeps pdm to one candidate"
# pdm はプールを持てないので、プールを空にする指定を実行しない
has "$SETUP" '`pdm` では実行しない（プールを持てない）' "ichy-setup skips the pool clear for pdm"

# AC-011: ichy-mode の子起動（難易度でプールから1件、先頭が既定、列の外は選ばない、上限 high）
has "$MODE" '子を起動する直前に、ロールのプールを読む' "ichy-mode reads the role pool before a child launch"
has "$MODE" 'この起動の難易度で1件を選ぶ' "ichy-mode picks one pool entry by difficulty"
has "$MODE" '判断が付かないとき、または列を読めないときは先頭（保存値）' "ichy-mode falls back to the primary"
has "$MODE" '列の外のモデルは選ばない' "ichy-mode never picks outside the pool"
has "$MODE" 'get <role> claude_pool' "ichy-mode names the claude pool read"

# AC-011: shared/hosts.md（SKILL.md の HOSTS.md は symlink）
has "$HOSTS" '## 難易度でプールから選ぶ' "hosts.md has the pool selection section"
has "$HOSTS" '<role>_claude_pool' "hosts.md names claude_pool"
has "$HOSTS" '<role>_cursor_pool` があれば、その先頭の slug' "hosts.md resolves the Cursor pool primary"
has "$HOSTS" '<role>_claude_pool` があれば、その先頭の slug' "hosts.md resolves the Claude Code pool primary"
has "$HOSTS" 'arena の候補は、従来どおり列の先頭3件' "hosts.md keeps the arena candidates at the first three entries"
# プールのフラグは他ホストでも書ける（拒否しない）と書く
has "$HOSTS" 'プールのフラグ（`--pool` / `--cursor-pool` / `--claude-pool`）は検出ホストに関係なく書ける' "hosts.md says pool flags are written on any host"
has "$HOSTS" '`--inherit` は列を消さない' "hosts.md says --inherit keeps the pool"

echo "test-pool-docs: OK"
