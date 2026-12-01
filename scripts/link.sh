#!/usr/bin/env bash
# Link skills and extensions into pi's user directories, and skills and agents into Cursor's and Claude Code's.
#
#   ./scripts/link.sh            # link
#   ./scripts/link.sh --dry-run
#   ./scripts/link.sh --unlink
#
# Targets:
#   skills (pi):          ${PI_SKILLS_DIR:-$HOME/.agents/skills}
#   extensions (pi):      ${PI_EXTENSIONS_DIR:-$HOME/.pi/agent/extensions}
#   skills (cursor):      ${CURSOR_SKILLS_DIR:-$HOME/.cursor/skills}
#   agents (cursor):      ${CURSOR_AGENTS_DIR:-$HOME/.cursor/agents}
#   skills (claude):      ${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}
#   agents (claude):      ${CLAUDE_AGENTS_DIR:-$HOME/.claude/agents}
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
skills_dir="${PI_SKILLS_DIR:-$HOME/.agents/skills}"
extensions_dir="${PI_EXTENSIONS_DIR:-$HOME/.pi/agent/extensions}"
cursor_skills_dir="${CURSOR_SKILLS_DIR:-$HOME/.cursor/skills}"
cursor_agents_dir="${CURSOR_AGENTS_DIR:-$HOME/.cursor/agents}"
claude_skills_dir="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
claude_agents_dir="${CLAUDE_AGENTS_DIR:-$HOME/.claude/agents}"
mode="link"

for arg in "$@"; do
  case "$arg" in
    --dry-run) mode="dry-run" ;;
    --unlink) mode="unlink" ;;
    -h | --help)
      sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

status=0

link_one() { # <source> <link-path>
  local src="$1" link="$2"

  if [[ "$mode" == "unlink" ]]; then
    if [[ -L "$link" ]]; then
      rm "$link"
      echo "unlinked $link"
    fi
    return 0
  fi

  if [[ -e "$link" && ! -L "$link" ]]; then
    echo "skip: $link already exists and is not a symlink" >&2
    return 1
  fi

  if [[ "$mode" == "dry-run" ]]; then
    echo "would link $link -> $src"
  else
    ln -sfn "$src" "$link"
    echo "linked $link -> $src"
  fi
  return 0
}

[[ -d "$skills_dir" || "$mode" == "dry-run" ]] || mkdir -p "$skills_dir"
[[ -d "$extensions_dir" || "$mode" == "dry-run" ]] || mkdir -p "$extensions_dir"
[[ -d "$cursor_skills_dir" || "$mode" == "dry-run" ]] || mkdir -p "$cursor_skills_dir"
[[ -d "$cursor_agents_dir" || "$mode" == "dry-run" ]] || mkdir -p "$cursor_agents_dir"
[[ -d "$claude_skills_dir" || "$mode" == "dry-run" ]] || mkdir -p "$claude_skills_dir"
[[ -d "$claude_agents_dir" || "$mode" == "dry-run" ]] || mkdir -p "$claude_agents_dir"

for skill_md in "$repo_root"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || continue
  skill_dir="$(dirname "$skill_md")"
  skill_name="$(basename "$skill_dir")"
  link_one "$skill_dir" "$skills_dir/$skill_name" || status=1
  link_one "$skill_dir" "$cursor_skills_dir/$skill_name" || status=1
  link_one "$skill_dir" "$claude_skills_dir/$skill_name" || status=1
done

# extensions/*.ts|*.js は 1 ファイル 1 拡張としてリンクする（pi は extensions/*.ts を読む）
shopt -s nullglob
for ext in "$repo_root"/extensions/*.ts "$repo_root"/extensions/*.js; do
  link_one "$ext" "$extensions_dir/$(basename "$ext")" || status=1
done
for agent in "$repo_root"/agents/*.md; do
  link_one "$agent" "$cursor_agents_dir/$(basename "$agent")" || status=1
  link_one "$agent" "$claude_agents_dir/$(basename "$agent")" || status=1
done
shopt -u nullglob

exit "$status"
