#!/usr/bin/env bash
# Capture or show the PdM baseline snapshot for ichy-mode (model + effort at start).
#
#   pdm-baseline.sh capture [--slug <cursor-slug>] [--effort <level>]
#   pdm-baseline.sh show
#
# capture overwrites the runtime snapshot for this repo and agent session.
# It does not write models.conf. Cursor uses --slug, else the model the title hook saved.
# The effort is --effort when given; else pi: PI_REASONING_LEVEL, Cursor: the
# slug suffix, Claude Code: CLAUDE_CODE_EFFORT_LEVEL. Otherwise effort= is empty.
# Exit: 0 ok / 2 usage or validation / 3 nested (ICHY_MODE_SUBAGENT=1 on capture)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODELS="${ICHY_MODELS_SH:-$SCRIPT_DIR/../../ichy-setup/scripts/ichy-models.sh}"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

if [[ "${1:-}" == capture && "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
  printf 'pdm-baseline: refusing nested capture\n' >&2
  exit 3
fi

case "${1:-}" in
  capture | show)
    exec bash "$MODELS" pdm-baseline "$@"
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    usage
    exit 2
    ;;
esac