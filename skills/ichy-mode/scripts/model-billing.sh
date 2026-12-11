#!/usr/bin/env bash
# Print the billing kind of one pi provider: subscription or payg.
#
#   model-billing.sh <provider> [--auth <path>]
#
# stdout is one line, "subscription" or "payg", and the exit is 0.
# This does not judge model strength or session difficulty.
#
# Rules, in order:
#   1. A provider in the known subscription table is subscription, whatever
#      auth.json says. The table is every provider in pi's
#      docs/subscriptions.md, plus claude-code and cursor.
#   2. Otherwise auth.json decides: an entry whose type is oauth is
#      subscription. Any other type, no entry, or no auth.json is payg.
#
# auth.json is --auth, else ${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json.
# Only the type field is read; keys and tokens are never printed.
#
# Exit: 0 printed / 2 usage (no provider, two providers, an invalid name,
# an unknown option) / 3 auth.json unreadable or not valid JSON, or python3
# missing when auth.json has to be read. Exit 2 and 3 print nothing on stdout.
set -euo pipefail

KNOWN_SUBSCRIPTIONS="openai openai-codex github-copilot google-ai-ultra kimi-coding meta xai opencode-go zai zai-coding-cn qwen-token-plan qwen-token-plan-cn qwen-token-plan-individual qwen-token-plan-individual-cn xiaomi-token-plan-ams xiaomi-token-plan-sgp xiaomi-token-plan-cn claude-code cursor"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die() {
  printf 'model-billing: %s\n' "$*" >&2
  exit 2
}

provider=""
have_provider=0
auth=""
have_auth=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --auth)
      [[ $# -ge 2 && -n "$2" ]] || die "--auth needs a value"
      [[ "$have_auth" -eq 0 ]] || die "duplicate --auth"
      auth="$2"
      have_auth=1
      shift 2
      ;;
    --auth=*)
      [[ "$have_auth" -eq 0 ]] || die "duplicate --auth"
      auth="${1#*=}"
      [[ -n "$auth" ]] || die "--auth needs a value"
      have_auth=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ "$have_provider" -eq 0 ]] || die "only one provider is accepted"
      provider="$1"
      have_provider=1
      shift
      ;;
  esac
done

[[ "$have_provider" -eq 1 && -n "$provider" ]] || die "a provider is required"
if [[ ! "$provider" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
  die "invalid provider"
fi

for known in $KNOWN_SUBSCRIPTIONS; do
  if [[ "$provider" == "$known" ]]; then
    printf 'subscription\n'
    exit 0
  fi
done

if [[ "$have_auth" -eq 0 ]]; then
  auth="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/auth.json"
fi

if [[ ! -e "$auth" ]]; then
  printf 'payg\n'
  exit 0
fi
if [[ ! -f "$auth" || ! -r "$auth" ]]; then
  printf 'model-billing: cannot read auth: %s\n' "$auth" >&2
  exit 3
fi
if ! command -v python3 >/dev/null 2>&1; then
  printf 'model-billing: python3 not found\n' >&2
  exit 3
fi

set +e
kind="$(python3 - "$auth" "$provider" <<'PY'
import json
import sys

path, provider = sys.argv[1], sys.argv[2]
try:
    with open(path, encoding="utf-8") as handle:
        data = json.load(handle)
except (OSError, ValueError):
    sys.exit(3)
if not isinstance(data, dict):
    sys.exit(3)
entry = data.get(provider)
if isinstance(entry, dict) and entry.get("type") == "oauth":
    print("subscription")
else:
    print("payg")
PY
)"
ec=$?
set -e
if [[ "$ec" -ne 0 ]]; then
  printf 'model-billing: cannot parse auth: %s\n' "$auth" >&2
  exit 3
fi
case "$kind" in
  subscription | payg) printf '%s\n' "$kind" ;;
  *)
    printf 'model-billing: cannot parse auth: %s\n' "$auth" >&2
    exit 3
    ;;
esac
