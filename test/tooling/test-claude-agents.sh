#!/usr/bin/env bash
# Claude Code のワーカーエージェント定義とリンクの契約テスト。
# - agents/*.md は name が stem と一致し、ネスト禁止の disallowedTools: Agent を持つ
# - Cursor のパーサを壊す1行カンマ区切りの tools: を使っていない
# - link.sh が CLAUDE_AGENTS_DIR / CLAUDE_SKILLS_DIR へリンクする
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-claude-agents: FAIL: $*" >&2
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

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

worker_count=0
for agent in "$ROOT"/agents/*.md; do
  [[ -e "$agent" ]] || fail "no worker agents"
  stem="$(basename "$agent" .md)"
  got="$(front_name "$agent")"
  [[ "$got" == "$stem" ]] || fail "agent frontmatter name '$got' != $stem"
  # ネスト禁止は disallowedTools で担保する（Claude の Agent / Task を落とす）
  grep -qxF 'disallowedTools: Agent' "$agent" || fail "$stem.md must declare disallowedTools: Agent"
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

# リンク: claude のユーザーディレクトリ（tmp に差し替え）へ skills と agents を配る
export PISTACK_BIN_DIR="$tmp/bin"
export PI_SKILLS_DIR="$tmp/pi-skills"
export PI_EXTENSIONS_DIR="$tmp/pi-extensions"
export CURSOR_SKILLS_DIR="$tmp/cursor-skills"
export CURSOR_AGENTS_DIR="$tmp/cursor-agents"
export CLAUDE_SKILLS_DIR="$tmp/claude-skills"
export CLAUDE_AGENTS_DIR="$tmp/claude-agents"
# hook の登録先もホームの外へ向け、既定値が残っても実ホームに届かないよう HOME も差し替える
export CLAUDE_HOOKS_DIR="$tmp/claude-hooks"
export CLAUDE_SETTINGS_FILE="$tmp/claude-settings.json"
export CURSOR_HOOKS_DIR="$tmp/cursor-hooks"
export CURSOR_HOOKS_FILE="$tmp/cursor-hooks.json"
export HOME="$tmp/home"
mkdir -p "$HOME"

"$ROOT/scripts/link.sh" >/dev/null
[[ ! -e "$CLAUDE_SKILLS_DIR/ichy-autonomous" && ! -L "$CLAUDE_SKILLS_DIR/ichy-autonomous" ]] || fail "claude skill ichy-autonomous must not be linked (internal skill)"
[[ -L "$CLAUDE_SKILLS_DIR/ichy-mode" ]] || fail "claude skill ichy-mode is not linked"
[[ -L "$CLAUDE_AGENTS_DIR/ichy-execute.md" ]] || fail "claude agent ichy-execute.md is not linked"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  link="$CLAUDE_AGENTS_DIR/$stem.md"
  [[ -L "$link" ]] || fail "$link is not a symlink"
  [[ "$(readlink "$link")" == "$ROOT/agents/$stem.md" ]] || fail "unexpected claude agent target: $(readlink "$link")"
done

"$ROOT/scripts/link.sh" --unlink >/dev/null
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  link="$CLAUDE_AGENTS_DIR/$stem.md"
  [[ -e "$link" || -L "$link" ]] && fail "unlink left $link"
done
[[ -e "$CLAUDE_SKILLS_DIR/ichy-mode" || -L "$CLAUDE_SKILLS_DIR/ichy-mode" ]] && fail "unlink left claude skills"

echo "test-claude-agents: OK"
