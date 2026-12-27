#!/usr/bin/env bash
# Signal that the PdM starts running on its own: before it tells the user that
# they can step away, and before a step it does itself instead of launching a child.
#
#   self-step-start.sh
#
# Run it alone, by absolute path, right before the message or the step. The terminal title
# (hooks/pistack-title.mjs, extensions/pistack-title.ts) sees this command being
# run and shows the session as running on its own. The script itself changes
# nothing and prints nothing, so it also succeeds where no hook is installed.
# Running it again has the same result.
#
# Exit: 0 ok / 2 usage / 3 nested (ICHY_MODE_SUBAGENT=1)
set -euo pipefail

if [[ $# -gt 0 ]]; then
  printf 'usage: self-step-start.sh\n' >&2
  exit 2
fi

if [[ "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
  printf 'self-step-start: refusing nested start\n' >&2
  exit 3
fi
