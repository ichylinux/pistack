#!/usr/bin/env bash
# Link skills and extensions into pi's user directories, and skills, agents and the title hook into Cursor's and Claude Code's.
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
#   hooks (claude):       ${CLAUDE_HOOKS_DIR:-$HOME/.claude/hooks}, registered in ${CLAUDE_SETTINGS_FILE:-$HOME/.claude/settings.json}
#   hooks (cursor):       ${CURSOR_HOOKS_DIR:-$HOME/.cursor/hooks}, registered in ${CURSOR_HOOKS_FILE:-$HOME/.cursor/hooks.json}
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
skills_dir="${PI_SKILLS_DIR:-$HOME/.agents/skills}"
extensions_dir="${PI_EXTENSIONS_DIR:-$HOME/.pi/agent/extensions}"
cursor_skills_dir="${CURSOR_SKILLS_DIR:-$HOME/.cursor/skills}"
cursor_agents_dir="${CURSOR_AGENTS_DIR:-$HOME/.cursor/agents}"
claude_skills_dir="${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}"
claude_agents_dir="${CLAUDE_AGENTS_DIR:-$HOME/.claude/agents}"
claude_hooks_dir="${CLAUDE_HOOKS_DIR:-$HOME/.claude/hooks}"
claude_settings_file="${CLAUDE_SETTINGS_FILE:-$HOME/.claude/settings.json}"
cursor_hooks_dir="${CURSOR_HOOKS_DIR:-$HOME/.cursor/hooks}"
cursor_hooks_file="${CURSOR_HOOKS_FILE:-$HOME/.cursor/hooks.json}"
mode="link"

for arg in "$@"; do
  case "$arg" in
    --dry-run) mode="dry-run" ;;
    --unlink) mode="unlink" ;;
    -h | --help)
      sed -n '2,16p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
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
[[ -d "$claude_hooks_dir" || "$mode" != "link" ]] || mkdir -p "$claude_hooks_dir"
[[ -d "$cursor_hooks_dir" || "$mode" != "link" ]] || mkdir -p "$cursor_hooks_dir"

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

# タイトルの hook: ホストの hooks ディレクトリへリンクし、ホストの hooks 設定に登録する
register_hook() { # <host> <config-file> <hook-link>
  local host="$1" file="$2" hook="$3"
  local quoted="${hook//\'/\'\\\'\'}"
  local command="node '$quoted'"
  case "$mode" in
    dry-run)
      echo "would register $host hooks in $file -> $command"
      ;;
    unlink)
      if command -v node >/dev/null 2>&1; then
        node "$repo_root/scripts/hook-config.mjs" uninstall --host "$host" --file "$file" || return 1
      elif [[ -f "$file" ]]; then
        echo "skip: node not found; $host hooks not unregistered from $file" >&2
      fi
      ;;
    *)
      if ! command -v node >/dev/null 2>&1; then
        echo "skip: node not found; $host hooks not registered in $file" >&2
        return 0
      fi
      node "$repo_root/scripts/hook-config.mjs" install --host "$host" --file "$file" --command "$command" || return 1
      ;;
  esac
  return 0
}

hook_src="$repo_root/hooks/pistack-title.mjs"
if [[ -f "$hook_src" ]]; then
  if [[ "$mode" == "unlink" ]]; then
    register_hook claude "$claude_settings_file" "$claude_hooks_dir/pistack-title.mjs" || status=1
    register_hook cursor "$cursor_hooks_file" "$cursor_hooks_dir/pistack-title.mjs" || status=1
    link_one "$hook_src" "$claude_hooks_dir/pistack-title.mjs" || status=1
    link_one "$hook_src" "$cursor_hooks_dir/pistack-title.mjs" || status=1
  else
    if link_one "$hook_src" "$claude_hooks_dir/pistack-title.mjs"; then
      register_hook claude "$claude_settings_file" "$claude_hooks_dir/pistack-title.mjs" || status=1
    else
      status=1
    fi
    if link_one "$hook_src" "$cursor_hooks_dir/pistack-title.mjs"; then
      register_hook cursor "$cursor_hooks_file" "$cursor_hooks_dir/pistack-title.mjs" || status=1
    else
      status=1
    fi
  fi
fi

exit "$status"
