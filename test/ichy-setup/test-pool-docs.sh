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

# AC-007..AC-010: 候補は1件ずつ確定し、確定した順のプールになる。数件に絞らない。
has "$SETUP" '1件ずつ確定する' "ichy-setup confirms one candidate at a time"
has "$SETUP" 'candidates` のモデル名を全件' "ichy-setup lists every model name"
has "$SETUP" 'candidates --name' "ichy-setup lists the real candidates of one name"
has "$SETUP" 'ここで終える' "ichy-setup can stop after the first confirmed entry"
has "$SETUP" '`pdm` は単一選択のまま、1件確定したところで終わる' "ichy-setup stops pdm after one entry"
has "$SETUP" 'slug を推測して並べない' "ichy-setup does not invent slugs"
has "$SETUP" 'どちらの聞き方かは `HOSTS.md` のモデル節に従う' "ichy-setup points the asking style at hosts.md"
if grep -qF '番号をカンマで並べてよい' "$SETUP"; then
  fail "old comma selection remains in ichy-setup"
fi
if grep -qF '候補を数件に絞って提示する。全件を貼らない' "$SETUP"; then
  fail "old shortlist instruction remains in ichy-setup"
fi
has "$SETUP" 'candidates` の出力を全件使う' "ichy-setup uses the full candidates output"
has "$SETUP" 'slug を1件ずつ使う' "cursor and claude take one slug at a time"
has "$SETUP" 'effort は聞かない' "ichy-setup does not ask for effort"
has "$SETUP" 'ユーザが確定する値に `@<effort>` を明示したときだけ' "effort is stored only when the user wrote it"
has "$SETUP" '候補を2件以上確定したら、確定した順にプール（列）として書く' "ichy-setup writes a pool in confirmation order"
has "$SETUP" '| `candidates [--name N] [--provider P]` |' "ichy-setup's script table names candidates"
has "$SETUP" '候補を数件に絞ること' "ichy-setup forbids a shortlist"
has "$SETUP" 'effort を聞くこと' "ichy-setup forbids asking for effort"
has "$SETUP" 'プールの要素に `@<effort>` を付けること' "ichy-setup forbids an effort on a pool entry"
# プールの要素の @ はモデル ID の一部。effort はプールに持たせない。実在しない要素は列を返すときに外れる
for f in "$SETUP" "$MODE" "$HOSTS"; do
  if grep -qF 'provider/model[@effort]' "$f" || grep -qF 'provider/model@effort' "$f"; then
    fail "the old provider/model@effort pool format remains in ${f#"$ROOT"/}"
  fi
done
has "$SETUP" '要素の `@` はモデル ID の一部である' "ichy-setup reads @ as part of the model id"
has "$SETUP" 'プールは effort を持たない' "ichy-setup keeps effort out of the pool"
has "$SETUP" '`pi --list-models` に無い要素は、列を返すときに外れる' "ichy-setup drops unlisted pool entries on read"
has "$SETUP" '`pool` の要素は検証しない' "ichy-setup's --check does not check pool entries"
has "$HOSTS" '`@` はモデル ID の一部である（例: `cursor/claude-opus-5.5@300k`）' "hosts.md reads @ as part of the model id"
has "$HOSTS" '`pi --list-models` に無い要素を外して返す' "hosts.md drops unlisted pool entries on read"
has "$HOSTS" '保存された列をそのまま返す' "hosts.md keeps the stored pool without a model list"
has "$HOSTS" '`set --check` は要素の実在で拒否しない' "hosts.md says --check does not refuse pool entries"
has "$MODE" '`@` はモデル ID の一部である（エフォートは持たない）' "ichy-mode reads @ as part of the model id"
has "$SETUP" '一覧 CLI が無いホストの slug を推測して並べること' "ichy-setup forbids invented slug lists"
has "$SETUP" '番号をカンマで並べて、一度に複数の候補を確定すること' "ichy-setup forbids comma selection"
# 手順5の単一値と親継承は残す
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
# candidates: pi builds the name list; Cursor and Claude Code have no list CLI
has "$HOSTS" 'ichy-models.sh candidates' "hosts.md names the candidates command"
has "$HOSTS" 'その provider の実モデル ID' "hosts.md describes --provider"
has "$HOSTS" 'そのモデル名の実候補' "hosts.md describes --name"
has "$HOSTS" '一覧 CLI が無い' "hosts.md says cursor and claude have no list CLI"
has "$HOSTS" 'ichy-setup は pi で、`candidates` のモデル名と `--name` の実候補の2段で1件ずつ確定する' "hosts.md says pi asks in two steps"
has "$SETUP" 'N件目の段の現在値を既存プールのN番目の要素とする' "ichy-setup fixes the current value of the Nth step"
has "$SETUP" '同じ要素について聞き直すのは1回だけである' "ichy-setup limits re-asking to once per element"

echo "test-pool-docs: OK"
