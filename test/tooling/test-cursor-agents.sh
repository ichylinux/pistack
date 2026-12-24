#!/usr/bin/env bash
# Cursor ワーカーエージェントの frontmatter と配布方法の契約テスト。
# 配布は link.sh のユーザーディレクトリリンクだけで、リポジトリ内に Cursor 用の複製は置かない。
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

desc_of() {
  awk '
    BEGIN { in_fm = 0 }
    /^---$/ { in_fm++; next }
    in_fm == 1 && /^description:[[:space:]]*/ {
      sub(/^description:[[:space:]]*/, "")
      sub(/[[:space:]]*$/, "")
      print
      exit
    }
  ' "$1"
}

# プラグイン配布はしない（.cursor-plugin を戻すなら、このテストと README を同時に直す）
[[ ! -e "$ROOT/.cursor-plugin" ]] || fail "must not ship .cursor-plugin"

# リポジトリ内にスキルとエージェントのリンクは置かない（ユーザーディレクトリと skills/、agents/ が正）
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

# ichy-autonomous / ichy-mode / ichy-setup は親専用でワーカーを持たない
for name in ichy-autonomous ichy-mode ichy-setup; do
  if [[ -e "$ROOT/agents/$name.md" || -L "$ROOT/agents/$name.md" ]]; then
    fail "unexpected agent file: agents/$name.md"
  fi
done

# ワーカーの frontmatter name はファイル名と一致する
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
  desc="$(desc_of "$agent")"
  case "$desc" in
    *'a person invokes'* | *'skill directly'* | *'top-level entry'*)
      fail "$stem.md description still describes a direct invocation: $desc"
      ;;
  esac
  case "$desc" in
    *'ichy-mode'*'Internal worker'*'not a direct entry point'*) ;;
    *) fail "$stem.md description must say it is an internal worker spawned by ichy-mode, not a direct entry point: $desc" ;;
  esac
  if grep -qF '../skills/' "$agent"; then
    fail "$stem.md must not fall back to ../skills/"
  fi
  grep -qF '1. 親が渡した SKILL.md の絶対パスを、他の作業より先に読む。' "$agent" ||
    fail "$stem.md must read the parent-provided SKILL.md absolute path first"
  grep -qF 'SKILL.md の絶対パスが無いことを返す' "$agent" ||
    fail "$stem.md must stop and report a missing absolute SKILL.md path"
  grep -qF 'ホームのスキルディレクトリは探さない' "$agent" ||
    fail "$stem.md must not search home skill directories"
  worker_count=$((worker_count + 1))
done
[[ "$worker_count" -gt 0 ]] || fail "no worker agents"

echo "test-cursor-agents: OK"
