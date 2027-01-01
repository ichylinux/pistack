#!/usr/bin/env bash
# Print the session slug for a title.
#
#   session-slug.sh "<title>"
#
# stdout is one line: the slug. It is the same slug that session-claim.sh
# --title, new-review-file.sh, new-spec-file.sh, and new-ask-file.sh use:
# lower case, whitespace runs to -, each of / \ : * ? " < > | to -, runs of -
# squeezed, leading and trailing - removed, cut to 40 UTF-8 code points, and
# untitled when nothing is left. Exit 2 on a usage error.
set -euo pipefail

source "${BASH_SOURCE[0]%/*}/slug-lib.sh"

if [[ $# -ne 1 ]]; then
  echo "usage: session-slug.sh \"<title>\"" >&2
  exit 2
fi

claim_slug_from_title "$1"
