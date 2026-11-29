#!/usr/bin/env bash
# Link every skill in skills/ into the pi skill directory.
#
#   ./scripts/link-skills.sh            # link into ${PI_SKILLS_DIR:-$HOME/.agents/skills}
#   ./scripts/link-skills.sh --dry-run
#   ./scripts/link-skills.sh --unlink
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
target_dir="${PI_SKILLS_DIR:-$HOME/.agents/skills}"
mode="link"

for arg in "$@"; do
  case "$arg" in
    --dry-run) mode="dry-run" ;;
    --unlink) mode="unlink" ;;
    -h | --help)
      sed -n '2,7p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

[[ -d "$target_dir" ]] || mkdir -p "$target_dir"

status=0
for skill_md in "$repo_root"/skills/*/SKILL.md; do
  skill_dir="$(dirname "$skill_md")"
  name="$(basename "$skill_dir")"
  link="$target_dir/$name"

  if [[ "$mode" == "unlink" ]]; then
    if [[ -L "$link" ]]; then
      rm "$link"
      echo "unlinked $link"
    fi
    continue
  fi

  if [[ -e "$link" && ! -L "$link" ]]; then
    echo "skip: $link already exists and is not a symlink" >&2
    status=1
    continue
  fi

  if [[ "$mode" == "dry-run" ]]; then
    echo "would link $link -> $skill_dir"
  else
    ln -sfn "$skill_dir" "$link"
    echo "linked $link -> $skill_dir"
  fi
done

exit "$status"
