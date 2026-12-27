#!/usr/bin/env bash
# Link skills, extensions and commands into user directories for pi, Cursor and Claude Code.
#
#   ./scripts/link.sh            # link
#   ./scripts/link.sh --dry-run
#   ./scripts/link.sh --unlink
#
# Targets:
#   bin:                  ${PISTACK_BIN_DIR:-$HOME/.local/bin}
#   skills (pi):          ${PI_SKILLS_DIR:-$HOME/.agents/skills}
#   extensions (pi):      ${PI_EXTENSIONS_DIR:-$HOME/.pi/agent/extensions}
#   skills (cursor):      ${CURSOR_SKILLS_DIR:-$HOME/.cursor/skills}
#   skills (claude):      ${CLAUDE_SKILLS_DIR:-$HOME/.claude/skills}
#   hooks (claude):       ${CLAUDE_HOOKS_DIR:-$HOME/.claude/hooks}, registered in ${CLAUDE_SETTINGS_FILE:-$HOME/.claude/settings.json}
#   hooks (cursor):       ${CURSOR_HOOKS_DIR:-$HOME/.cursor/hooks}, registered in ${CURSOR_HOOKS_FILE:-$HOME/.cursor/hooks.json}
#
# No subagent definitions are linked. Old links made by earlier versions are removed from:
#   agents (cursor):      ${CURSOR_AGENTS_DIR:-$HOME/.cursor/agents}
#   agents (claude):      ${CLAUDE_AGENTS_DIR:-$HOME/.claude/agents}
set -euo pipefail

# リポジトリの実パス。旧版が作った symlink のリンク先と字句的に比較する。
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
bin_dir="${PISTACK_BIN_DIR:-$HOME/.local/bin}"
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
      awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}"
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

status=0

# ユーザが直接呼ぶ入口のスキル。これ以外は内部スキルで、リンクしない。
# ichy-autonomous は内部スキル（bin/ichy-durable が --skill で読む）。
is_distributed_skill() { # <skill-name>
  case "$1" in
    ichy-mode | ichy-setup) return 0 ;;
    *) return 1 ;;
  esac
}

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

# link のときだけ出力先を作る。dry-run と unlink はディレクトリを作らない。
if [[ "$mode" == "link" ]]; then
  [[ -d "$bin_dir" ]] || mkdir -p "$bin_dir"
  [[ -d "$skills_dir" ]] || mkdir -p "$skills_dir"
  [[ -d "$extensions_dir" ]] || mkdir -p "$extensions_dir"
  [[ -d "$cursor_skills_dir" ]] || mkdir -p "$cursor_skills_dir"
  [[ -d "$claude_skills_dir" ]] || mkdir -p "$claude_skills_dir"
  [[ -d "$claude_hooks_dir" ]] || mkdir -p "$claude_hooks_dir"
  [[ -d "$cursor_hooks_dir" ]] || mkdir -p "$cursor_hooks_dir"
fi

# パスを字句的に正規化する（. と .. を畳み、シンボリックリンクは解決しない）。
normalize_path() { # <absolute-or-relative-path>
  local p="$1" result="" part
  local old_ifs="$IFS"
  local had_noglob=0
  case $- in *f*) had_noglob=1 ;; esac
  set -f
  IFS="/"
  for part in $p; do
    case "$part" in
      "" | ".") ;;
      "..")
        if [[ -n "$result" ]]; then
          result="${result%/*}"
        fi
        ;;
      *) result="$result/$part" ;;
    esac
  done
  IFS="$old_ifs"
  [[ "$had_noglob" == 1 ]] || set +f
  printf '%s' "${result:-/}"
}

# 旧版の link.sh が作った symlink だけを外す。リンク先の実在は問わない。
cleanup_old_link() { # <link-path> <old-target>
  local link="$1" expected="$2"
  local target resolved link_dir

  if [[ -L "$link" ]]; then
    target="$(readlink "$link")"
    case "$target" in
      /*) ;;
      *)
        link_dir="$(dirname "$link")"
        if [[ "$link_dir" != /* ]]; then
          link_dir="$(pwd -P)/$link_dir"
        fi
        target="$link_dir/$target"
        ;;
    esac
    resolved="$(normalize_path "$target")"
    if [[ "$resolved" == "$expected" ]]; then
      if [[ "$mode" == "dry-run" ]]; then
        echo "would unlink $link"
      else
        rm "$link"
        echo "unlinked $link"
      fi
      return 0
    fi
    if [[ "$mode" != "unlink" ]]; then
      echo "skip: $link already exists and points elsewhere" >&2
      return 1
    fi
    return 0
  fi

  if [[ -e "$link" ]]; then
    if [[ "$mode" != "unlink" ]]; then
      echo "skip: $link already exists and is not a symlink" >&2
      return 1
    fi
  fi
  return 0
}

# 内部スキルは配布しない。3ホストに残る旧 symlink だけを掃除する。
for skill_md in "$repo_root"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || continue
  skill_name="$(basename "$(dirname "$skill_md")")"
  is_distributed_skill "$skill_name" && continue
  cleanup_old_link "$skills_dir/$skill_name" "$repo_root/skills/$skill_name" || status=1
  cleanup_old_link "$cursor_skills_dir/$skill_name" "$repo_root/skills/$skill_name" || status=1
  cleanup_old_link "$claude_skills_dir/$skill_name" "$repo_root/skills/$skill_name" || status=1
done

# サブエージェント定義は配布しない（Cursor の / 候補に全件載り、定義の側では隠せない）。
# 旧版がリンクした定義はリポジトリに残っていないので、名前はここに固定で持つ。
# この位置には何も置かないので、実体や別の場所を指すリンクが残っても失敗にしない。
for agent_name in ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review; do
  cleanup_old_link "$cursor_agents_dir/$agent_name.md" "$repo_root/agents/$agent_name.md" || true
  cleanup_old_link "$claude_agents_dir/$agent_name.md" "$repo_root/agents/$agent_name.md" || true
done

# 配布リンクは is_distributed_skill のスキルだけ。
for skill_md in "$repo_root"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || continue
  skill_dir="$(dirname "$skill_md")"
  skill_name="$(basename "$skill_dir")"
  is_distributed_skill "$skill_name" || continue
  link_one "$skill_dir" "$skills_dir/$skill_name" || status=1
  link_one "$skill_dir" "$cursor_skills_dir/$skill_name" || status=1
  link_one "$skill_dir" "$claude_skills_dir/$skill_name" || status=1
done

# bin/* と extensions/*.ts|*.js をリンクする
shopt -s nullglob
for cmd in "$repo_root"/bin/*; do
  [[ -f "$cmd" || -L "$cmd" ]] || continue
  link_one "$cmd" "$bin_dir/$(basename "$cmd")" || status=1
done
for ext in "$repo_root"/extensions/*.ts "$repo_root"/extensions/*.js; do
  link_one "$ext" "$extensions_dir/$(basename "$ext")" || status=1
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
