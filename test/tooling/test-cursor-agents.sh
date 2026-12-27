#!/usr/bin/env bash
# Cursor への配布方法と、スキルの frontmatter の契約テスト。
# 配布は link.sh のユーザーディレクトリリンクだけで、リポジトリ内に Cursor 用の複製もサブエージェント定義も置かない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-cursor-agents: FAIL: $*" >&2
  exit 1
}

front_name() {
  awk '
    BEGIN { in_fm = 0 }
    /^---$/ { in_fm++; next }
    in_fm == 1 && /^name:[[:space:]]*/ {
      sub(/^name:[[:space:]]*/, "")
      sub(/[[:space:]]*$/, "")
      print
      exit
    }
  ' "$1"
}

# プラグイン配布はしない（.cursor-plugin を戻すなら、このテストと README を同時に直す）
[[ ! -e "$ROOT/.cursor-plugin" ]] || fail "must not ship .cursor-plugin"

# リポジトリ内にスキルとエージェントのリンクは置かない（ユーザーディレクトリと skills/ が正）
[[ ! -e "$ROOT/.cursor/skills" ]] || fail "must not ship .cursor/skills"
[[ ! -e "$ROOT/.cursor/agents" ]] || fail "must not ship .cursor/agents"

# スキルの frontmatter name はディレクトリ名と一致する
skill_count=0
for skill_md in "$ROOT"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || fail "no skills"
  skill_name="$(basename "$(dirname "$skill_md")")"
  got="$(front_name "$skill_md")"
  [[ "$got" == "$skill_name" ]] || fail "skill frontmatter name '$got' != $skill_name"
  skill_count=$((skill_count + 1))
done
[[ "$skill_count" -gt 0 ]] || fail "no skills"

# サブエージェント定義は持たない（配布すると Cursor の / 候補に全件載る）
[[ ! -e "$ROOT/agents" ]] || fail "must not ship agents/ (subagent definitions are not distributed)"

echo "test-cursor-agents: OK"
