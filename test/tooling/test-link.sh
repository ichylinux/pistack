#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-link: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PI_SKILLS_DIR="$tmp/skills"
export PI_EXTENSIONS_DIR="$tmp/extensions"
export CURSOR_SKILLS_DIR="$tmp/cursor-skills"
export CURSOR_AGENTS_DIR="$tmp/cursor-agents"
export CLAUDE_SKILLS_DIR="$tmp/claude-skills"
export CLAUDE_AGENTS_DIR="$tmp/claude-agents"

ext_src="$ROOT/extensions/pistack-title.ts"
ext_link="$PI_EXTENSIONS_DIR/pistack-title.ts"
[[ -f "$ext_src" ]] || fail "missing $ext_src"

# dry-run は何も作らない
"$ROOT/scripts/link.sh" --dry-run >/dev/null
[[ -e "$PI_EXTENSIONS_DIR" ]] && fail "dry-run created $PI_EXTENSIONS_DIR"
[[ -e "$CURSOR_SKILLS_DIR" ]] && fail "dry-run created $CURSOR_SKILLS_DIR"
[[ -e "$CURSOR_AGENTS_DIR" ]] && fail "dry-run created $CURSOR_AGENTS_DIR"
[[ -e "$CLAUDE_SKILLS_DIR" ]] && fail "dry-run created $CLAUDE_SKILLS_DIR"
[[ -e "$CLAUDE_AGENTS_DIR" ]] && fail "dry-run created $CLAUDE_AGENTS_DIR"

# link: スキルと同じく 1 ファイル 1 拡張でリンクする
"$ROOT/scripts/link.sh" >/dev/null
[[ -L "$ext_link" ]] || fail "$ext_link is not a symlink"
[[ "$(readlink "$ext_link")" == "$ext_src" ]] || fail "unexpected target: $(readlink "$ext_link")"
[[ -L "$PI_SKILLS_DIR/ichy-review" ]] || fail "skills are no longer linked"
[[ -L "$CURSOR_SKILLS_DIR/ichy-review" ]] || fail "cursor skill link missing"
[[ "$(readlink "$CURSOR_SKILLS_DIR/ichy-review")" == "$ROOT/skills/ichy-review" ]] || fail "unexpected cursor skill target: $(readlink "$CURSOR_SKILLS_DIR/ichy-review")"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CURSOR_AGENTS_DIR/$stem.md"
  agent_src="$ROOT/agents/$stem.md"
  [[ -L "$agent_link" ]] || fail "$agent_link is not a symlink"
  [[ "$(readlink "$agent_link")" == "$agent_src" ]] || fail "unexpected agent target: $(readlink "$agent_link")"
done

# claude: skills と agents を ~/.claude の代わりのディレクトリへリンクする
[[ -L "$CLAUDE_SKILLS_DIR/ichy-review" ]] || fail "claude skill link missing"
[[ "$(readlink "$CLAUDE_SKILLS_DIR/ichy-review")" == "$ROOT/skills/ichy-review" ]] || fail "unexpected claude skill target: $(readlink "$CLAUDE_SKILLS_DIR/ichy-review")"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CLAUDE_AGENTS_DIR/$stem.md"
  agent_src="$ROOT/agents/$stem.md"
  [[ -L "$agent_link" ]] || fail "$agent_link is not a symlink"
  [[ "$(readlink "$agent_link")" == "$agent_src" ]] || fail "unexpected claude agent target: $(readlink "$agent_link")"
done

# unlink: 拡張のリンクも外す
"$ROOT/scripts/link.sh" --unlink >/dev/null
[[ -e "$ext_link" || -L "$ext_link" ]] && fail "unlink left $ext_link"
[[ -e "$PI_SKILLS_DIR/ichy-review" || -L "$PI_SKILLS_DIR/ichy-review" ]] && fail "unlink left skills"
[[ -e "$CURSOR_SKILLS_DIR/ichy-review" || -L "$CURSOR_SKILLS_DIR/ichy-review" ]] && fail "unlink left cursor skills"
for stem in ichy-execute ichy-review ichy-fix ichy-retrospective ichy-cleanup; do
  agent_link="$CURSOR_AGENTS_DIR/$stem.md"
  [[ -e "$agent_link" || -L "$agent_link" ]] && fail "unlink left $agent_link"
  agent_link="$CLAUDE_AGENTS_DIR/$stem.md"
  [[ -e "$agent_link" || -L "$agent_link" ]] && fail "unlink left $agent_link"
done
[[ -e "$CLAUDE_SKILLS_DIR/ichy-review" || -L "$CLAUDE_SKILLS_DIR/ichy-review" ]] && fail "unlink left claude skills"

# リンク先が実ファイルならスキップして exit 1
printf 'not a symlink\n' >"$ext_link"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $ext_link exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $ext_link" || fail "missing skip message: $out"
rm -f "$ext_link"

agent_real="$CURSOR_AGENTS_DIR/ichy-execute.md"
rm -f "$agent_real"
printf 'not a symlink\n' >"$agent_real"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $agent_real exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $agent_real" || fail "missing agent skip message: $out"
rm -f "$agent_real"

claude_agent_real="$CLAUDE_AGENTS_DIR/ichy-review.md"
rm -f "$claude_agent_real"
printf 'not a symlink\n' >"$claude_agent_real"
if out="$("$ROOT/scripts/link.sh" 2>&1)"; then
  fail "link.sh should exit 1 when $claude_agent_real exists and is not a symlink"
fi
printf '%s' "$out" | grep -qF "skip: $claude_agent_real" || fail "missing claude agent skip message: $out"
rm -f "$claude_agent_real"

# README に拡張の置き場所とターゲットが書かれている
grep -qF 'extensions/' "$ROOT/README.md" || fail "README should mention extensions/"
grep -qF 'PI_EXTENSIONS_DIR' "$ROOT/README.md" || fail "README should mention PI_EXTENSIONS_DIR"
grep -qF 'CURSOR_SKILLS_DIR' "$ROOT/README.md" || fail "README should mention CURSOR_SKILLS_DIR"
grep -qF 'CURSOR_AGENTS_DIR' "$ROOT/README.md" || fail "README should mention CURSOR_AGENTS_DIR"
grep -qF 'CLAUDE_SKILLS_DIR' "$ROOT/README.md" || fail "README should mention CLAUDE_SKILLS_DIR"
grep -qF 'CLAUDE_AGENTS_DIR' "$ROOT/README.md" || fail "README should mention CLAUDE_AGENTS_DIR"

echo "test-link: OK"
