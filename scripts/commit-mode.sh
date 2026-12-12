#!/usr/bin/env bash
# Print how this process should publish changes that belong on the default branch.
#
#   pr        commit, push, and open a pull request
#   resolved  ichy-mode commits once when a session completes with nothing left;
#             no push, no pull request, and no other commit unless the user asked
#   none      do not commit or push unless the user asked
#
# ICHY_COMMIT_MODE=pr, resolved, or none wins. Any other value exits 2.
# Unset: pr for a Cursor Cloud Agent (CURSOR_AGENT set and
# CURSOR_CONVERSATION_ID starting with bc-) and for Claude Code on the web
# (CLAUDE_CODE_REMOTE=true). pi, a local Cursor session, and a local
# Claude Code session print resolved.
set -euo pipefail

mode="${ICHY_COMMIT_MODE:-}"
case "$mode" in
  pr | resolved | none)
    printf '%s\n' "$mode"
    exit 0
    ;;
  "")
    ;;
  *)
    echo "commit-mode: unknown ICHY_COMMIT_MODE: $mode" >&2
    exit 2
    ;;
esac

if [[ -n "${CURSOR_AGENT:-}" && "${CURSOR_CONVERSATION_ID:-}" == bc-* ]]; then
  printf 'pr\n'
  exit 0
fi

if [[ "${CLAUDE_CODE_REMOTE:-}" == true ]]; then
  printf 'pr\n'
  exit 0
fi

printf 'resolved\n'
