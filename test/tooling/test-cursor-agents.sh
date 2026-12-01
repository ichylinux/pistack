#!/usr/bin/env bash
# Cursor ワーカーエージェントのリンクと frontmatter の契約テスト。
# プラグイン配布（.cursor-plugin）は廃止したので、リポジトリ内で配るのは agents リンクだけ。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-cursor-agents: FAIL: $*" >&2
  exit 1
}

resolve() {
  node -e 'const fs=require("fs"); console.log(fs.realpathSync(process.argv[1]))' "$1"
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

# リポジトリ内にスキルのリンクは置かない（ユーザーディレクトリと skills/ が正）
[[ ! -e "$ROOT/.cursor/skills" ]] || fail "must not ship .cursor/skills"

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

# ichy-mode / ichy-setup は親専用でワーカーを持たない
for name in ichy-mode ichy-setup; do
  if [[ -e "$ROOT/agents/$name.md" || -L "$ROOT/agents/$name.md" ]]; then
    fail "unexpected agent file: agents/$name.md"
  fi
done

# ワーカーは agents/<stem>.md を .cursor/agents/<stem>.md からリンクする
worker_count=0
for agent in "$ROOT"/agents/*.md; do
  [[ -e "$agent" ]] || fail "no worker agents"
  stem="$(basename "$agent" .md)"
  got="$(front_name "$agent")"
  [[ "$got" == "$stem" ]] || fail "agent frontmatter name '$got' != $stem"
  # Cursor 3.32 のパーサは1行カンマ区切りの tools を実際に読む。使わない。
  if grep -qE '^tools:[[:space:]]*[^[:space:]]*,' "$agent"; then
    fail "$stem.md must not use a one-line comma-separated tools: list"
  fi
  link="$ROOT/.cursor/agents/$stem.md"
  [[ -L "$link" ]] || fail "$link is not a symlink"
  [[ "$(resolve "$link")" == "$(resolve "$agent")" ]] || fail "$link does not resolve to $agent"
  worker_count=$((worker_count + 1))
done
[[ "$worker_count" -gt 0 ]] || fail "no worker agents"

echo "test-cursor-agents: OK"
