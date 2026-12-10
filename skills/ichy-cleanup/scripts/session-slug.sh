#!/usr/bin/env bash
# Print the session slug of a title on one line.
#
#   session-slug.sh "<title>"
#
# The slug is the one the SPEC / REVIEW / ASK file names and the claim use:
# lowercase, whitespace runs to "-", /\:*?"<>| to "-", repeated "-" squeezed,
# leading and trailing "-" removed, cut at 40 UTF-8 code points, "untitled"
# when empty.
# Exit: 0 printed / 2 usage
set -euo pipefail

if [[ $# -lt 1 || -z "${*// /}" ]]; then
  echo "usage: $(basename "$0") <title>" >&2
  exit 2
fi

source "${BASH_SOURCE[0]%/*}/claim.sh"
claim_slug_from_title "$*"
