#!/usr/bin/env bash
# Link skills and prompt templates into pi's user directories.
#
#   ./scripts/link.sh            # link
#   ./scripts/link.sh --dry-run
#   ./scripts/link.sh --unlink
#
# Targets: ${PI_SKILLS_DIR:-$HOME/.agents/skills} and ${PI_PROMPTS_DIR:-$HOME/.pi/agent/prompts}
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
skills_dir="${PI_SKILLS_DIR:-$HOME/.agents/skills}"
prompts_dir="${PI_PROMPTS_DIR:-$HOME/.pi/agent/prompts}"
mode="link"

for arg in "$@"; do
  case "$arg" in
    --dry-run) mode="dry-run" ;;
    --unlink) mode="unlink" ;;
    -h | --help)
      sed -n '2,9p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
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
[[ -d "$prompts_dir" || "$mode" == "dry-run" ]] || mkdir -p "$prompts_dir"

for skill_md in "$repo_root"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || continue
  skill_dir="$(dirname "$skill_md")"
  link_one "$skill_dir" "$skills_dir/$(basename "$skill_dir")" || status=1
done

for prompt in "$repo_root"/prompts/*.md; do
  [[ -e "$prompt" ]] || continue
  link_one "$prompt" "$prompts_dir/$(basename "$prompt")" || status=1
done

exit "$status"
