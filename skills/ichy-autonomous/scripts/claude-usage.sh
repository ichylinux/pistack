#!/usr/bin/env bash
# Read Claude Code OAuth 5-hour and 7-day usage utilization and reset epochs.
#
#   claude-usage.sh [--from <file>]
#
# Without --from, reads ~/.claude/.credentials.json inside python3 (never on
# argv or in environment variables) and sends GET
# https://api.anthropic.com/api/oauth/usage with anthropic-beta: oauth-2025-04-20
# and a 20-second timeout. With --from <file>, parses a saved JSON payload.
#
# Prints four lines on stdout:
#   five_hour_utilization=<number>
#   five_hour_resets_at=<epoch or empty>
#   seven_day_utilization=<number>
#   seven_day_resets_at=<epoch or empty>
#
# Exit: 0 ok / 2 usage / 3 missing python3, missing credentials, HTTP error, or
#       malformed payload (stdout is empty on every non-zero exit).
set -euo pipefail

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

from_file=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --from)
      if [[ $# -lt 2 || -z "$2" ]]; then
        printf 'claude-usage: --from requires a file path\n' >&2
        exit 2
      fi
      from_file="$2"
      shift 2
      ;;
    --from=*)
      from_file="${1#*=}"
      if [[ -z "$from_file" ]]; then
        printf 'claude-usage: --from requires a file path\n' >&2
        exit 2
      fi
      shift
      ;;
    *)
      printf 'claude-usage: unknown argument: %s\n' "$1" >&2
      exit 2
      ;;
  esac
done

if ! command -v python3 >/dev/null 2>&1; then
  printf 'claude-usage: python3 not found\n' >&2
  exit 3
fi

exec python3 - "$from_file" <<'PY'
import datetime
import json
import math
import os
import re
import sys
import urllib.error
import urllib.request

USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
BETA_HEADER = "oauth-2025-04-20"
TIMEOUT_SECONDS = 20
EPOCH_ZERO = datetime.datetime(1970, 1, 1, tzinfo=datetime.timezone.utc)
ISO_RE = re.compile(
    r"^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2})(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})$"
)


def fail(msg):
    sys.stderr.write("claude-usage: %s\n" % msg)
    sys.exit(3)


def parse_reset_epoch(val):
    if val is None or val == "":
        return ""
    if not isinstance(val, str):
        fail("invalid resets_at type")
    m = ISO_RE.match(val)
    if not m:
        fail("invalid resets_at timestamp")
    base, tz = m.group(1), m.group(2)
    if tz == "Z":
        tz = "+0000"
    elif len(tz) == 6 and tz[3] == ":":
        tz = tz[:3] + tz[4:]
    try:
        dt = datetime.datetime.strptime(base + tz, "%Y-%m-%dT%H:%M:%S%z")
    except ValueError:
        fail("invalid resets_at calendar value")
    delta = dt - EPOCH_ZERO
    return str(int(delta.total_seconds()))


def parse_window(root, key):
    win = root.get(key)
    if not isinstance(win, dict):
        fail("missing window: %s" % key)
    if "utilization" not in win:
        fail("missing utilization in %s" % key)
    util = win["utilization"]
    if isinstance(util, bool) or not isinstance(util, (int, float)):
        fail("invalid utilization in %s" % key)
    if not math.isfinite(float(util)):
        fail("non-finite utilization in %s" % key)
    resets = parse_reset_epoch(win.get("resets_at"))
    return str(util), resets


def load_payload_from_file(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            raw = fh.read()
    except OSError:
        fail("cannot read input file")
    try:
        return json.loads(raw)
    except ValueError:
        fail("invalid JSON in input file")


def load_payload_from_http():
    home = os.environ.get("HOME", "")
    if not home:
        fail("HOME is not set")
    cred_path = os.path.join(home, ".claude", ".credentials.json")
    try:
        with open(cred_path, "r", encoding="utf-8") as fh:
            cred_raw = fh.read()
    except OSError:
        fail("credentials file not found or unreadable")
    try:
        creds = json.loads(cred_raw)
    except ValueError:
        fail("invalid JSON in credentials file")
    if not isinstance(creds, dict):
        fail("invalid credentials structure")
    oauth = creds.get("claudeAiOauth")
    if not isinstance(oauth, dict):
        fail("missing claudeAiOauth in credentials")
    token = oauth.get("accessToken")
    if not isinstance(token, str) or not token.strip():
        fail("missing accessToken in credentials")
    if any(ch in token for ch in ("\r", "\n", "\x00")):
        fail("invalid characters in accessToken")

    req = urllib.request.Request(
        USAGE_URL,
        headers={
            "Authorization": "Bearer " + token,
            "anthropic-beta": BETA_HEADER,
            "Accept": "application/json",
        },
        method="GET",
    )
    del token
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT_SECONDS) as resp:
            body = resp.read().decode("utf-8", errors="strict")
    except urllib.error.HTTPError as err:
        fail("usage API returned HTTP %d" % int(err.code))
    except Exception:
        fail("usage API request failed")

    try:
        return json.loads(body)
    except ValueError:
        fail("invalid JSON from usage API")


def main():
    from_file = sys.argv[1]
    if from_file:
        data = load_payload_from_file(from_file)
    else:
        data = load_payload_from_http()
    if not isinstance(data, dict):
        fail("usage payload is not an object")
    fh_u, fh_r = parse_window(data, "five_hour")
    sd_u, sd_r = parse_window(data, "seven_day")
    sys.stdout.write(
        "five_hour_utilization=%s\n"
        "five_hour_resets_at=%s\n"
        "seven_day_utilization=%s\n"
        "seven_day_resets_at=%s\n" % (fh_u, fh_r, sd_u, sd_r)
    )


if __name__ == "__main__":
    main()
PY
