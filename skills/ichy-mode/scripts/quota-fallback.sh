#!/usr/bin/env bash
# Detect a terminal usage-limit failure or an interrupted provider connection,
# and choose the next model from the list.
#
#   quota-fallback.sh match [--file <path>] [--failed-provider <p>]
#       [--auth <path>] [--emit-kind | --emit-window]
#   quota-fallback.sh interrupted [--file <path>]
#   quota-fallback.sh select --role <implementer|reviewer|techlead|staff>
#       [--failed-provider <p>] [--failed-model <m>] [--subscription-rate-limit]
#       [--other-provider]
#       [--resolved-provider <p>] [--resolved-model <m>]
#       [--effort <level>]
#       [--exclude <provider/model|inherit>]... [--state <file>]
#       [--models-store <path>] [--cursor-list <path>] [--list-models <path>]
#       [--auth <path>] [--strength <provider/model|inherit>=<weaker|same|stronger>]...
#   quota-fallback.sh clear --state <file>
#
# --state <file> keeps the exclusions of one launch sequence (one child step)
# so the caller does not repeat them: every select records the failed
# provider/model in the file, and the chosen provider/model or inherit when
# it exits 0, and excludes everything the file already holds. With --state,
# an exit 0 prints one more line, attempt=<n>, the number of fallbacks chosen
# in that file so far. The file and its directory are created when missing.
# Lines are "failed" or "chosen", a tab, and provider/model or inherit, or
# "blocked", a tab, and a provider (written by --other-provider).
# --exclude still works and adds to the file's list.
# clear removes that file so the next launch sequence starts with no exclusion
# and attempt counts from 0. It prints state=cleared (also when the file was
# missing) and exits 0. Exit 2 on usage, a symlink, or a path that is not a
# regular file.
# match reads stdin when --file is omitted. Exit 0 when the text contains a
# terminal usage-limit pattern, else when --failed-provider names a
# subscription provider and the text contains a subscription rate-limit
# pattern, else 1. Patterns are case-sensitive substrings and live only in
# this file. Temporary throttling (429 / rate limit / too many requests alone)
# is not a pattern. --emit-kind prints one line to stdout on exit 0: terminal
# or subscription_rate. --emit-window prints one line to stdout on exit 0:
# seven_day when the text names the weekly limit, else unknown. The two
# --emit options together exit 2. --auth is passed to model-billing.sh.
#
# interrupted reads stdin when --file is omitted. Exit 0 and one line,
# connection or rate_limit, when the child ended on a dropped provider
# connection or on temporary throttling; else exit 1. The caller runs match
# first: a usage limit wins. These patterns are case-insensitive regular
# expressions. Only the last 20 lines are read, after dropping the lines that
# are not the final error of the child: timestamped SDK log lines (the Cursor
# SDK logs a failed background sync as a closed stream while the run goes on),
# extension errors, warnings, and SDK debug lines. A cancellation or an abort
# (Cancelled: / ... aborted) is never an interruption.
#
# select reads the [pi] model list (`ichy-models.sh get pool`,
# ICHY_SETUP_CONFIG) and treats it as the candidates, with an implicit
# inherit at the end. --role only picks the strength range.
# Exit 0 prints either "inherit" or provider/model/thinking.
# Exit 1 when the list is unset. Exit 2 on usage or a bad value.
# Exit 3 when pi, python3, or the model list is required and missing.
# Exit 4 stops: inherit would rerun the failed model, or nothing remains.
# The order is the list order. inherit is adopted unless its resolved
# provider and model both equal the failed pair, inherit is excluded, or the
# resolved pair is excluded (a failed or chosen line of the state, or
# --exclude), in which case selection stops. Every path ends in this one rule.
# --resolved-* is the parent provider and model, and inherit resolves to it
# (models.conf holds no role model). Empty --failed-* uses that resolved pair
# as the model that just failed, because that launch passed no explicit
# provider or model.
# A concrete candidate is skipped when it is excluded, absent from
# pi --list-models (line 1 is the header), the same provider with the same
# base id (@256k, @500k, @300k, @1m, a trailing -fast, and :fast, :slow,
# :free stripped repeatedly), its output price is 0 or missing, or
# |candidate-failed|/failed >= 0.5.
# Subscription first: before the list order above, the concrete candidates
# in front of the first inherit entry are scanned once, and the first one
# that model-billing.sh calls subscription and that passes every skip rule
# above is adopted. When none does, the list order above decides. A
# candidate whose billing cannot be read counts as payg. --auth is passed to
# model-billing.sh.
# A failed output price of 0 or missing, including a provider the price
# file does not contain, ends the search: no concrete entry can be compared,
# and the inherit rule above decides.
# Prices come from models-store.json cost.output. Effort stays as --effort
# unless the candidate's supported levels omit it; the nearest level is then
# used, and a tie takes the earlier level in:
# off none minimal low medium high xhigh max.
# cursor levels come from cursor-sdk-model-list.json reasoning_effort values.
# Other providers use thinkingLevelMap keys whose value is not null.
# A model with no level information keeps --effort.
# --strength labels a list entry against the PdM model (the caller judges
# it; no strength table lives here). Every label, inherit included, is
# checked before anything is selected or written to the state: the entry is
# inherit or a list entry, the label is weaker, same or stronger, and no
# entry is labelled twice; otherwise exit 2. With one or more labels, the
# entries strength-range.sh filter does not print for the role are skipped in
# both passes of a tier. The concrete entries are tried tier by tier: the
# ones in range (or the nearest when none is in range), then the others, one
# tier per distance to the baseline (same is 0 away, weaker and stronger are
# 1 away), nearest first; subscription first applies inside each tier. The
# implicit inherit is tried once, after every concrete tier, by the inherit
# rule above; its label does not change the selection. The range is taken
# over the entries left after the exclusions (state, --exclude, the failed
# pair). Without --strength, or when the role range does not apply (no
# baseline), selection is unchanged.
#
# --other-provider is for an interrupted child: the next model has to come from
# a provider that has not failed in this launch sequence. The failed provider
# and the providers of every failed line of the state are blocked, and with
# --state they are recorded, so a later select in the same sequence (with or
# without this option) does not return to them. No price is compared: a missing
# or distant price skips nothing. The other rules stay (exclusions,
# pi --list-models, subscription first, the --strength tiers). inherit is
# adopted only when its resolved provider is known and not blocked. When the
# failed provider is not known, or nothing remains, exit 4.
#
# Exit: 0 chosen / 1 unset / 2 usage / 3 prerequisite / 4 stop.
set -euo pipefail

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die() {
  printf 'quota-fallback: %s\n' "$*" >&2
  exit 2
}

# Literal substrings. Do not add throttling text here (rate_limit_patterns).
terminal_patterns() {
  printf '%s\n' \
    'GoUsageLimitError' \
    'FreeUsageLimitError' \
    'Monthly usage limit reached' \
    'available balance' \
    'insufficient_quota' \
    'out of budget' \
    'quota exceeded' \
    'billing' \
    'subscription_sharing_usage_limit_exceeded' \
    'subscription_sharing_workplace_individual_usage_limit_exceeded' \
    'code 1308'
}

# Subscription account/plan rate limits (including 5-hour, session, and weekly
# window limits), not transient throttles. Only used when --failed-provider
# names a subscription provider.
subscription_rate_patterns() {
  printf '%s\n' \
    "exceed your account's rate limit" \
    'Monthly Google AI Ultra allowance reached' \
    'is not available on the Google AI Ultra plan' \
    'reached your monthly' \
    "reached today's" \
    'hit your 5-hour limit' \
    'hit your session limit' \
    'hit your weekly limit'
}

# The subscription pattern above that names the 7-day window.
seven_day_patterns() {
  printf '%s\n' 'hit your weekly limit'
}

# Extended regular expressions, case-insensitive. A dropped connection to the
# provider, whatever the provider. Server errors (5xx) and overload are not here.
# A bare "timeout" is not here either: a bad setting also names it.
connection_patterns() {
  printf '%s\n' \
    'cursor sdk run interrupted' \
    'network.?error' \
    'connection.?error' \
    '(connection|socket).{0,24} (refused|lost|closed|reset|stalled|timed out)' \
    '(^|[^a-z0-9_])(ECONNRESET|ECONNABORTED|ECONNREFUSED|ETIMEDOUT|ENETUNREACH|ENOTFOUND|EAI_AGAIN|EPIPE)([^a-z0-9_]|$)' \
    '(^|[^a-z0-9_])(NGHTTP2_[A-Z_]+|ERR_HTTP2_(STREAM|SESSION)_[A-Z_]+)' \
    '(stream|session) closed with error code' \
    'other side closed' \
    'socket hang up' \
    'fetch failed' \
    '(stream|operation|request|connect|headers|body)[a-z ]{0,24} timed out' \
    '(stream|operation|request|connection|connect|headers|body|socket)[ _-]?timeout( ?error|[^a-z0-9_: ]|$)' \
    'request to [^ ]+ failed, reason:' \
    'reset before headers' \
    'websocket.?(closed|error)' \
    'http/?2 stream failed' \
    'http2 request did not get a response' \
    'pending stream has been canceled' \
    'stream was interrupted' \
    'stream (ended|disconnected) (before|without)' \
    'cut short after the reply had begun' \
    '^(error: )?terminated$'
}

# Extended regular expressions, case-insensitive. Temporary throttling. A bare
# 429 counts only as a status: at the start of the line, or after status, code,
# http, or error.
rate_limit_patterns() {
  printf '%s\n' \
    'rate.?limit' \
    'too many requests' \
    'throttling ?(error|exception)' \
    'rate increased too quickly' \
    'resource.?exhausted' \
    '^(error: ?)?429([^0-9a-z]|$)' \
    '(status|code|http|error)[^a-z0-9]{1,4}429([^0-9a-z]|$)'
}

# Lines of the child stderr that are not its final error.
noise_patterns() {
  printf '%s\n' \
    '^[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)? +(TRACE|DEBUG|INFO|WARN|ERROR) ' \
    '^Extension error \(' \
    '^Warning: ' \
    '^\[pi-cursor-sdk:' \
    '^[[:space:]]*$'
}

cancel_patterns() {
  printf '%s\n' \
    '^(error: )?cancelled: ' \
    '^(error: )?(this |the )?(operation|request) (was )?aborted'
}

cmd_interrupted() {
  local file="" text esc
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file)
        [[ $# -ge 2 && -n "$2" ]] || die "--file needs a value"
        file="$2"
        shift 2
        ;;
      --file=*)
        file="${1#*=}"
        [[ -n "$file" ]] || die "--file needs a value"
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done
  if [[ -n "$file" ]]; then
    [[ -r "$file" ]] || die "cannot read --file: $file"
  else
    file="/dev/stdin"
  fi
  esc="$(printf '\033')"
  text="$(LC_ALL=C sed -e "s/${esc}\\[[0-9;]*m//g" -e 's/\r$//' "$file" \
    | LC_ALL=C grep -aEv -e "$(noise_patterns)" | tail -n 20)" || true
  [[ -n "$text" ]] || exit 1
  if LC_ALL=C grep -aEiq -e "$(cancel_patterns)" <<<"$text"; then
    exit 1
  fi
  if LC_ALL=C grep -aEiq -e "$(connection_patterns)" <<<"$text"; then
    printf 'connection\n'
  elif LC_ALL=C grep -aEiq -e "$(rate_limit_patterns)" <<<"$text"; then
    printf 'rate_limit\n'
  else
    exit 1
  fi
  exit 0
}

text_matches_patterns() { # <patterns newline-separated> <file-or-empty for stdin>
  local pats="$1" file="${2:-}"
  if [[ -n "$file" ]]; then
    PATS="$pats" awk '
      BEGIN { n = split(ENVIRON["PATS"], a, "\n") }
      {
        for (i = 1; i <= n; i++) {
          if (a[i] != "" && index($0, a[i]) > 0) { found = 1; exit }
        }
      }
      END { exit(found ? 0 : 1) }
    ' "$file"
    return $?
  fi
  PATS="$pats" awk '
    BEGIN { n = split(ENVIRON["PATS"], a, "\n") }
    {
      for (i = 1; i <= n; i++) {
        if (a[i] != "" && index($0, a[i]) > 0) { found = 1; exit }
      }
    }
    END { exit(found ? 0 : 1) }
  '
}

cmd_match() {
  local file="" failed_provider="" auth_path="" emit_kind=0 emit_window=0
  local script_dir kind=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --file)
        [[ $# -ge 2 ]] || die "--file needs a value"
        file="$2"
        shift 2
        ;;
      --file=*)
        file="${1#*=}"
        shift
        ;;
      --failed-provider)
        [[ $# -ge 2 ]] || die "--failed-provider needs a value"
        failed_provider="$2"
        shift 2
        ;;
      --failed-provider=*)
        failed_provider="${1#*=}"
        shift
        ;;
      --auth)
        [[ $# -ge 2 && -n "$2" ]] || die "--auth needs a value"
        auth_path="$2"
        shift 2
        ;;
      --auth=*)
        auth_path="${1#*=}"
        [[ -n "$auth_path" ]] || die "--auth needs a value"
        shift
        ;;
      --emit-kind)
        emit_kind=1
        shift
        ;;
      --emit-window)
        emit_window=1
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done
  [[ "$emit_kind" -eq 0 || "$emit_window" -eq 0 ]] || die "--emit-kind and --emit-window are exclusive"
  if [[ -n "$failed_provider" ]] && ! check_token "$failed_provider"; then
    die "invalid failed provider"
  fi
  if [[ -n "$file" ]]; then
    [[ -r "$file" ]] || die "cannot read --file: $file"
  elif [[ "$emit_window" -eq 1 ]]; then
    # The window needs another look at the text, and stdin can be read only once.
    MATCH_STDIN_COPY="$(mktemp)"
    trap 'rm -f "$MATCH_STDIN_COPY"' EXIT
    cat >"$MATCH_STDIN_COPY"
    file="$MATCH_STDIN_COPY"
  fi
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  is_subscription_provider() {
    local kind
    local -a billing_args=("$1")
    if [[ -n "$auth_path" ]]; then
      billing_args+=(--auth "$auth_path")
    fi
    kind="$(bash "$script_dir/model-billing.sh" "${billing_args[@]}" 2>/dev/null)" || return 1
    [[ "$kind" == "subscription" ]]
  }
  set +e
  if text_matches_patterns "$(terminal_patterns)" "$file"; then
    kind="terminal"
  elif [[ -n "$failed_provider" ]] && is_subscription_provider "$failed_provider" \
    && text_matches_patterns "$(subscription_rate_patterns)" "$file"; then
    kind="subscription_rate"
  else
    set -e
    exit 1
  fi
  set -e
  if [[ "$emit_kind" -eq 1 ]]; then
    printf '%s\n' "$kind"
  elif [[ "$emit_window" -eq 1 ]]; then
    if text_matches_patterns "$(seven_day_patterns)" "$file"; then
      printf 'seven_day\n'
    else
      printf 'unknown\n'
    fi
  fi
  exit 0
}

LEVEL_WORDS="off none minimal low medium high xhigh max"

is_level() {
  local word
  for word in $LEVEL_WORDS; do
    [[ "$1" == "$word" ]] && return 0
  done
  return 1
}

index_of() {
  local i=0 word
  for word in $LEVEL_WORDS; do
    if [[ "$1" == "$word" ]]; then
      printf '%s\n' "$i"
      return 0
    fi
    i=$((i + 1))
  done
  return 1
}

# The same characters as check_token in ichy-models.sh: ~ is in real model ids.
check_token() {
  case "$1" in
    '' | -* | *[!A-Za-z0-9._:/@+~-]*) return 1 ;;
  esac
  return 0
}

trim() {
  local s="$1"
  while [[ "$s" == [[:space:]]* ]]; do
    s="${s#?}"
  done
  while [[ "$s" == *[[:space:]] ]]; do
    s="${s%?}"
  done
  printf '%s\n' "$s"
}

base_id() {
  local id="$1" prev=""
  while [[ "$id" != "$prev" ]]; do
    prev="$id"
    case "$id" in
      *@256k) id="${id%@256k}" ;;
      *@500k) id="${id%@500k}" ;;
      *@300k) id="${id%@300k}" ;;
      *@1m) id="${id%@1m}" ;;
      *:fast) id="${id%:fast}" ;;
      *:slow) id="${id%:slow}" ;;
      *:free) id="${id%:free}" ;;
      *-fast) id="${id%-fast}" ;;
    esac
  done
  printf '%s\n' "$id"
}

round_effort() { # <effort> <supported levels or NONE/EMPTY>
  local effort="$1" supported="$2" word bi ei d best="" bestd="" besti=""
  if [[ -z "$effort" ]]; then
    return 0
  fi
  if [[ -z "$supported" || "$supported" == "NONE" || "$supported" == "EMPTY" ]]; then
    printf '%s\n' "$effort"
    return 0
  fi
  for word in $supported; do
    if [[ "$word" == "$effort" ]]; then
      printf '%s\n' "$effort"
      return 0
    fi
  done
  ei="$(index_of "$effort")" || {
    printf '%s\n' "$effort"
    return 0
  }
  for word in $supported; do
    bi="$(index_of "$word")" || continue
    d=$((ei - bi))
    if [[ "$d" -lt 0 ]]; then
      d=$((-d))
    fi
    if [[ -z "$best" || "$d" -lt "$bestd" || ( "$d" -eq "$bestd" && "$bi" -lt "$besti" ) ]]; then
      best="$word"
      bestd="$d"
      besti="$bi"
    fi
  done
  if [[ -z "$best" ]]; then
    printf '%s\n' "$effort"
  else
    printf '%s\n' "$best"
  fi
}

read_facts() { # <provider> <model>; prints price then levels
  local provider="$1" model="$2" out
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'quota-fallback: python3 not found\n' >&2
    return 1
  fi
  if ! out="$(
    python3 - "$models_store" "$cursor_list" "$provider" "$model" <<'PY'
import json
import sys

def load(path):
    if not path:
        return None
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except FileNotFoundError:
        return None
    except OSError:
        return None

def fmt(number):
    if isinstance(number, bool) or not isinstance(number, (int, float)):
        return None
    if number == 0:
        return "0"
    if isinstance(number, float):
        rendered = format(number, ".10f").rstrip("0").rstrip(".")
        return rendered if rendered else "0"
    return str(number)

store_path, cursor_path, provider, model = sys.argv[1:5]
store = load(store_path)
price = "MISSING"
levels = "NONE"
if isinstance(store, dict) and provider:
    prov = store.get(provider)
    models = prov.get("models") if isinstance(prov, dict) else None
    if isinstance(models, list):
        for item in models:
            if isinstance(item, dict) and item.get("id") == model:
                cost = item.get("cost")
                if isinstance(cost, dict) and "output" in cost:
                    rendered = fmt(cost.get("output"))
                    if rendered is not None:
                        price = rendered
                if provider != "cursor":
                    mapping = item.get("thinkingLevelMap")
                    if isinstance(mapping, dict):
                        supported = []
                        for key, value in mapping.items():
                            if value is not None and value != "":
                                supported.append(str(key))
                        levels = " ".join(supported) if supported else "EMPTY"
                break
if provider == "cursor":
    levels = "NONE"
    catalog = load(cursor_path)
    models = catalog.get("models") if isinstance(catalog, dict) else None
    if isinstance(models, list):
        for item in models:
            if not isinstance(item, dict) or item.get("id") != model:
                continue
            params = item.get("parameters")
            values = []
            found = False
            if isinstance(params, list):
                for param in params:
                    if not isinstance(param, dict) or param.get("id") != "reasoning_effort":
                        continue
                    found = True
                    for entry in param.get("values") or []:
                        if isinstance(entry, str) and entry:
                            values.append(entry)
                        elif isinstance(entry, dict):
                            token = entry.get("value")
                            if isinstance(token, str) and token:
                                values.append(token)
                    break
            if found:
                levels = " ".join(values) if values else "EMPTY"
            break
sys.stdout.write(price + "\n" + levels + "\n")
PY
  )"; then
    return 1
  fi
  printf '%s\n' "$out"
}

price_undecidable() {
  [[ "$1" == "MISSING" || "$1" == "0" ]]
}

price_too_far() {
  LC_ALL=C awk -v c="$1" -v f="$2" 'BEGIN {
    c += 0
    f += 0
    d = c - f
    if (d < 0) d = -d
    if (f == 0) exit 2
    if (d / f >= 0.5) exit 0
    exit 1
  }'
}

cmd_select() {
  local role="" failed_provider="" failed_model="" resolved_provider="" resolved_model=""
  local effort="" models_store="" cursor_list="" list_path="" auth_path=""
  local -a excludes=()
  local state_file=""
  local script_dir models_sh fallback rest entry prov model ex
  local facts failed_price="" cand_price cand_levels thinking tmp_dir=""
  local list_ready=0 have_failed_price=0 get_ec
  local subscription_rate_limit=0 other_provider=0
  local -a blocked=()
  local -a strength_labels=()
  local strength_allowed="" strength_on=0

  while [[ $# -gt 0 ]]; do
    case "$1" in
      --subscription-rate-limit)
        subscription_rate_limit=1
        shift
        ;;
      --other-provider)
        other_provider=1
        shift
        ;;
      --strength)
        [[ $# -ge 2 && -n "$2" ]] || die "--strength needs a value"
        strength_labels+=("$2")
        shift 2
        ;;
      --strength=*)
        [[ -n "${1#*=}" ]] || die "--strength needs a value"
        strength_labels+=("${1#*=}")
        shift
        ;;
      --role)
        [[ $# -ge 2 ]] || die "--role needs a value"
        role="$2"
        shift 2
        ;;
      --role=*)
        role="${1#*=}"
        shift
        ;;
      --failed-provider)
        [[ $# -ge 2 ]] || die "--failed-provider needs a value"
        failed_provider="$2"
        shift 2
        ;;
      --failed-provider=*)
        failed_provider="${1#*=}"
        shift
        ;;
      --failed-model)
        [[ $# -ge 2 ]] || die "--failed-model needs a value"
        failed_model="$2"
        shift 2
        ;;
      --failed-model=*)
        failed_model="${1#*=}"
        shift
        ;;
      --resolved-provider)
        [[ $# -ge 2 ]] || die "--resolved-provider needs a value"
        resolved_provider="$2"
        shift 2
        ;;
      --resolved-provider=*)
        resolved_provider="${1#*=}"
        shift
        ;;
      --resolved-model)
        [[ $# -ge 2 ]] || die "--resolved-model needs a value"
        resolved_model="$2"
        shift 2
        ;;
      --resolved-model=*)
        resolved_model="${1#*=}"
        shift
        ;;
      --effort)
        [[ $# -ge 2 ]] || die "--effort needs a value"
        effort="$2"
        shift 2
        ;;
      --effort=*)
        effort="${1#*=}"
        shift
        ;;
      --exclude)
        [[ $# -ge 2 ]] || die "--exclude needs a value"
        excludes+=("$2")
        shift 2
        ;;
      --exclude=*)
        excludes+=("${1#*=}")
        shift
        ;;
      --state)
        [[ $# -ge 2 && -n "$2" ]] || die "--state needs a value"
        state_file="$2"
        shift 2
        ;;
      --state=*)
        state_file="${1#*=}"
        [[ -n "$state_file" ]] || die "--state needs a value"
        shift
        ;;
      --models-store)
        [[ $# -ge 2 ]] || die "--models-store needs a value"
        models_store="$2"
        shift 2
        ;;
      --models-store=*)
        models_store="${1#*=}"
        shift
        ;;
      --cursor-list)
        [[ $# -ge 2 ]] || die "--cursor-list needs a value"
        cursor_list="$2"
        shift 2
        ;;
      --cursor-list=*)
        cursor_list="${1#*=}"
        shift
        ;;
      --list-models)
        [[ $# -ge 2 ]] || die "--list-models needs a value"
        list_path="$2"
        shift 2
        ;;
      --list-models=*)
        list_path="${1#*=}"
        shift
        ;;
      --auth)
        [[ $# -ge 2 && -n "$2" ]] || die "--auth needs a value"
        auth_path="$2"
        shift 2
        ;;
      --auth=*)
        auth_path="${1#*=}"
        [[ -n "$auth_path" ]] || die "--auth needs a value"
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        die "unknown option: $1"
        ;;
    esac
  done

  case "$role" in
    implementer | reviewer | techlead | staff) ;;
    *) die "unknown role: ${role:-<empty>} (expected implementer|reviewer|techlead|staff)" ;;
  esac
  if [[ -n "$effort" ]] && ! is_level "$effort"; then
    die "invalid effort: $effort"
  fi
  if [[ -n "$failed_provider" ]] && ! check_token "$failed_provider"; then
    die "invalid failed provider"
  fi
  if [[ -n "$failed_model" ]] && ! check_token "$failed_model"; then
    die "invalid failed model"
  fi
  if [[ -n "$resolved_provider" ]] && ! check_token "$resolved_provider"; then
    die "invalid resolved provider"
  fi
  if [[ -n "$resolved_model" ]] && ! check_token "$resolved_model"; then
    die "invalid resolved model"
  fi
  if [[ -n "$state_file" ]]; then
    if [[ -L "$state_file" ]]; then
      die "refusing symlink state: $state_file"
    fi
    if [[ -e "$state_file" && ! -f "$state_file" ]]; then
      die "state is not a file: $state_file"
    fi
    if [[ -f "$state_file" ]]; then
      local st_kind st_item
      while IFS=$'\t' read -r st_kind st_item || [[ -n "$st_kind" ]]; do
        [[ -n "$st_kind" ]] || continue
        case "$st_kind" in
          failed | chosen | blocked) ;;
          *) die "invalid state line in $state_file" ;;
        esac
        [[ -n "$st_item" ]] || die "invalid state line in $state_file"
        if [[ "$st_kind" == "blocked" ]]; then
          check_token "$st_item" || die "invalid state line in $state_file"
          blocked+=("$st_item")
          continue
        fi
        excludes+=("$st_item")
        if [[ "$st_kind" == "failed" && "$other_provider" -eq 1 ]]; then
          blocked+=("${st_item%%/*}")
        fi
      done <"$state_file"
    fi
  fi
  for ex in ${excludes[@]+"${excludes[@]}"}; do
    if [[ "$ex" == "inherit" ]]; then
      continue
    fi
    [[ "$ex" == */* ]] || die "invalid exclude: $ex"
    check_token "${ex%%/*}" || die "invalid exclude: $ex"
    check_token "${ex#*/}" || die "invalid exclude: $ex"
  done

  if [[ -z "$models_store" ]]; then
    models_store="${HOME}/.pi/agent/models-store.json"
  fi
  if [[ -z "$cursor_list" ]]; then
    cursor_list="${HOME}/.pi/agent/cursor-sdk-model-list.json"
  fi

  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  models_sh="$script_dir/../../ichy-setup/scripts/ichy-models.sh"
  [[ -f "$models_sh" ]] || die "missing $models_sh"
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/quota-fallback.XXXXXX")"
  trap 'rm -rf "$tmp_dir"' EXIT

  set +e
  fallback="$("$models_sh" get pool 2>"$tmp_dir/get.err")"
  get_ec=$?
  set -e
  if [[ "$get_ec" -eq 1 ]]; then
    printf 'quota-fallback: the model list is unset\n' >&2
    exit 1
  fi
  if [[ "$get_ec" -ne 0 ]]; then
    cat "$tmp_dir/get.err" >&2
    die "cannot read the model list"
  fi

  # Every --strength label, inherit included, is checked here, before a
  # selection is made or the state is written: <entry>=<label>, the entry is
  # inherit or one whole list entry (compared one by one, never as a
  # pattern), the label is weaker, same or stronger, and no entry is labelled
  # twice. Only the checked, trimmed <entry>=<label> pairs go on: every later
  # step reads these, not the raw arguments.
  if [[ ${#strength_labels[@]} -gt 0 ]]; then
    local sl_entry sl_label sl_seen=$'\n' one sl_e sl_found
    local -a sl_list=() sl_norm=()
    while IFS= read -r sl_e || [[ -n "$sl_e" ]]; do
      [[ -z "$sl_e" ]] || sl_list+=("$sl_e")
    done < <(printf '%s\n' "$fallback" | tr -d '[:blank:]\r' | tr ',' '\n')
    for one in "${strength_labels[@]}"; do
      [[ "$one" == *=* ]] || die "invalid --strength (expected <entry>=<label>): $one"
      sl_entry="$(trim "${one%=*}")"
      sl_label="$(trim "${one##*=}")"
      [[ -n "$sl_entry" ]] || die "invalid --strength (empty entry): $one"
      [[ "$sl_entry" != *[[:space:]]* ]] || die "invalid --strength (space in the entry): $one"
      case "$sl_label" in
        weaker | same | stronger) ;;
        *) die "invalid --strength label: ${sl_label:-<empty>} (expected: weaker same stronger)" ;;
      esac
      if [[ "$sl_entry" != "inherit" ]]; then
        sl_found=0
        for sl_e in ${sl_list[@]+"${sl_list[@]}"}; do
          [[ "$sl_e" == "$sl_entry" ]] && sl_found=1
        done
        [[ "$sl_found" -eq 1 ]] || die "invalid --strength: $sl_entry is not in the model list"
      fi
      [[ "$sl_seen" != *$'\n'"$sl_entry"$'\n'* ]] || die "invalid --strength: $sl_entry is labelled twice"
      sl_seen="$sl_seen$sl_entry"$'\n'
      sl_norm+=("$sl_entry=$sl_label")
    done
    strength_labels=("${sl_norm[@]}")
  fi

  # A restart that prints inherit passes no explicit provider or model, so
  # the pair that actually runs is the parent (--resolved-*). An empty failed
  # pair is that same launch.
  if [[ -z "$failed_provider" ]]; then
    failed_provider="$resolved_provider"
  fi
  if [[ -z "$failed_model" ]]; then
    failed_model="$resolved_model"
  fi
  if [[ "$other_provider" -eq 1 && -n "$failed_provider" ]]; then
    blocked+=("$failed_provider")
  fi

  is_blocked() { # <provider>
    local one
    for one in ${blocked[@]+"${blocked[@]}"}; do
      [[ "$one" == "$1" ]] && return 0
    done
    return 1
  }

  state_add() { # <failed|chosen> <item>
    [[ -n "$state_file" ]] || return 0
    local parent
    parent="$(dirname "$state_file")"
    [[ -d "$parent" ]] || mkdir -p "$parent"
    printf '%s\t%s\n' "$1" "$2" >>"$state_file"
  }
  state_attempt() {
    [[ -n "$state_file" ]] || return 0
    printf 'attempt=%s\n' "$(awk -F'\t' '$1 == "chosen" { n++ } END { print n + 0 }' "$state_file")"
  }

  is_excluded() {
    local item="$1" one
    for one in ${excludes[@]+"${excludes[@]}"}; do
      [[ "$one" == "$item" ]] && return 0
    done
    return 1
  }

  same_resolved_failed() {
    [[ "$resolved_provider" == "$failed_provider" && "$resolved_model" == "$failed_model" ]]
  }

  stop_select() {
    printf 'quota-fallback: stop\n' >&2
    exit 4
  }

  # The one final rule for inherit, from every path: it stops when inherit
  # would rerun the failed pair, when inherit is excluded, or when the parent
  # pair it resolves to already failed or was chosen in this sequence. Its
  # strength label plays no part.
  # A blocked parent provider stops it too, and --other-provider needs to know
  # which provider the parent is.
  finish_inherit() {
    if same_resolved_failed || is_excluded "inherit"; then
      stop_select
    fi
    if [[ -n "$resolved_provider" && -n "$resolved_model" ]] && is_excluded "$resolved_provider/$resolved_model"; then
      stop_select
    fi
    if [[ "$other_provider" -eq 1 && -z "$resolved_provider" ]] || is_blocked "$resolved_provider"; then
      stop_select
    fi
    state_add chosen inherit
    printf 'inherit\n'
    state_attempt
    exit 0
  }

  # Strength range: strength-range.sh decides which entries stay. The list
  # gets an inherit at the end when it has none, because inherit is the
  # implicit last resort.
  if [[ ${#strength_labels[@]} -gt 0 ]]; then
    local sr_entries sr_ec one
    local -a sr_args=()
    # inherit stays out of the filter: the groups and distances come from the
    # concrete entries alone, and inherit is judged last on its own.
    sr_entries="$(printf '%s' "$fallback" | tr -d '[:space:]' | tr ',' '\n' | grep -vxF inherit | paste -sd, -)" || true
    sr_args=(filter --role "$role" --entries "$sr_entries")
    for one in "${strength_labels[@]}"; do
      [[ "${one%%=*}" != "inherit" ]] || continue
      sr_args+=(--label "$one")
    done
    for one in ${excludes[@]+"${excludes[@]}"}; do
      sr_args+=(--exclude "$one")
    done
    if [[ -n "$failed_provider" && -n "$failed_model" ]]; then
      sr_args+=(--exclude "$failed_provider/$failed_model")
    fi
    # Entries of a blocked provider must not hold a place in the range.
    while IFS= read -r one; do
      if [[ -n "$one" ]] && is_blocked "${one%%/*}"; then
        sr_args+=(--exclude "$one")
      fi
    done < <(printf '%s\n' "$sr_entries" | tr ',' '\n')
    if [[ -z "$sr_entries" ]]; then
      strength_allowed=""
      sr_ec=1
    else
      set +e
      strength_allowed="$(bash "$script_dir/strength-range.sh" "${sr_args[@]}" 2>"$tmp_dir/strength.err")"
      sr_ec=$?
      set -e
    fi
    if [[ "$sr_ec" -eq 1 ]]; then
      strength_allowed=""
    elif [[ "$sr_ec" -ne 0 ]]; then
      cat "$tmp_dir/strength.err" >&2
      die "invalid --strength"
    fi
    strength_on=1
  fi

  # The state changes only after every check that can refuse the input
  # (the --strength labels above, and the strength filter).
  if [[ -n "$state_file" && -n "$failed_provider" && -n "$failed_model" ]]; then
    excludes+=("$failed_provider/$failed_model")
    if ! grep -qxF "failed"$'\t'"$failed_provider/$failed_model" "$state_file" 2>/dev/null; then
      state_add failed "$failed_provider/$failed_model"
    fi
  fi
  if [[ "$other_provider" -eq 1 ]]; then
    local bl
    for bl in ${blocked[@]+"${blocked[@]}"}; do
      if [[ -n "$state_file" ]] && ! grep -qxF "blocked"$'\t'"$bl" "$state_file" 2>/dev/null; then
        state_add blocked "$bl"
      fi
    done
    if [[ -z "$failed_provider" ]]; then
      printf 'quota-fallback: the failed provider is unknown\n' >&2
      stop_select
    fi
  fi

  # inherit is never part of a tier; it is judged once, last (finish_inherit).
  strength_ok() { # <provider/model|inherit>
    [[ "$strength_on" -eq 1 ]] || return 0
    [[ "$1" != "inherit" ]] || return 0
    grep -qxF -- "$1" <<<"$strength_allowed"
  }

  # 0 for same or no label, 1 for weaker or stronger (labels were checked).
  label_distance() { # <provider/model>
    local one l=""
    for one in "${strength_labels[@]}"; do
      [[ "$(trim "${one%=*}")" == "$1" ]] && l="$(trim "${one##*=}")"
    done
    if [[ -z "$l" || "$l" == "same" ]]; then printf '0\n'; else printf '1\n'; fi
  }

  ensure_list() {
    local pi_bin
    [[ "$list_ready" -eq 1 ]] && return 0
    if [[ -n "$list_path" ]]; then
      [[ -r "$list_path" ]] || {
        printf 'quota-fallback: cannot read list-models: %s\n' "$list_path" >&2
        exit 3
      }
      list_ready=1
      return 0
    fi
    pi_bin="${ICHY_PI:-pi}"
    if ! command -v "$pi_bin" >/dev/null 2>&1; then
      printf 'quota-fallback: pi not found\n' >&2
      exit 3
    fi
    list_path="$tmp_dir/list-models.txt"
    if ! "$pi_bin" --list-models >"$list_path" 2>/dev/null; then
      printf 'quota-fallback: pi --list-models failed\n' >&2
      exit 3
    fi
    list_ready=1
  }

  in_list() {
    ensure_list
    awk -v p="$1" -v m="$2" 'NR > 1 && $1 == p && $2 == m { found = 1 } END { exit(found ? 0 : 1) }' "$list_path"
  }

  is_same_variant() {
    local cand_provider="$1" cand_model="$2" left right
    [[ -n "$cand_model" && -n "$failed_model" ]] || return 1
    [[ "$cand_provider" == "$failed_provider" ]] || return 1
    left="$(base_id "$cand_model")"
    right="$(base_id "$failed_model")"
    [[ -n "$left" && "$left" == "$right" ]]
  }

  load_failed_price() {
    local got
    [[ "$have_failed_price" -eq 1 ]] && return 0
    have_failed_price=1
    if [[ -z "$failed_model" ]]; then
      failed_price="MISSING"
      return 0
    fi
    if ! got="$(read_facts "$failed_provider" "$failed_model")"; then
      printf 'quota-fallback: cannot read model facts\n' >&2
      exit 3
    fi
    failed_price="$(printf '%s\n' "$got" | sed -n '1p')"
  }

  is_subscription() { # <provider>
    local kind
    local -a billing_args=("$1")
    if [[ -n "$auth_path" ]]; then
      billing_args+=(--auth "$auth_path")
    fi
    kind="$(bash "$script_dir/model-billing.sh" "${billing_args[@]}" 2>/dev/null)" || return 1
    [[ "$kind" == "subscription" ]]
  }

  # Without a strength range a dead end ends in inherit. With one, a tier
  # never takes inherit: every concrete tier (in range, then out of range)
  # is tried first, and inherit is judged once after them.
  try_inherit() {
    if [[ "$strength_on" -eq 1 ]]; then
      return 1
    fi
    finish_inherit
  }

  # One selection pass over the entries strength_ok allows. It exits on a
  # pick and returns 1 when nothing in this tier can be taken.
  pass_select() {
  # Subscription first: the concrete entries in front of the first inherit.
  # Anything this pass cannot settle is left to the list-order pass below.
  rest="$fallback"
  while [[ -n "$rest" ]]; do
    entry="$(trim "${rest%%,*}")"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
    else
      rest=""
    fi
    [[ "$entry" != "inherit" ]] || break
    [[ "$entry" == */* ]] || continue
    prov="${entry%%/*}"
    model="${entry#*/}"
    check_token "$prov" || continue
    check_token "$model" || continue
    if is_excluded "$prov/$model" || ! strength_ok "$prov/$model" || ! in_list "$prov" "$model" || is_same_variant "$prov" "$model"; then
      continue
    fi
    ! is_blocked "$prov" || continue
    # Same provider shares the usage limit that just hit; leave it to list order.
    [[ "$prov" != "$failed_provider" ]] || continue
    if [[ "$other_provider" -eq 0 ]]; then
      load_failed_price
      if price_undecidable "$failed_price"; then
        break
      fi
    fi
    is_subscription "$prov" || continue
    if ! facts="$(read_facts "$prov" "$model")"; then
      printf 'quota-fallback: cannot read model facts\n' >&2
      exit 3
    fi
    cand_price="$(printf '%s\n' "$facts" | sed -n '1p')"
    cand_levels="$(printf '%s\n' "$facts" | sed -n '2p')"
    if [[ "$other_provider" -eq 0 ]] && { price_undecidable "$cand_price" || price_too_far "$cand_price" "$failed_price"; }; then
      continue
    fi
    thinking="$(round_effort "$effort" "$cand_levels")"
    if [[ -n "$thinking" ]] && ! is_level "$thinking"; then
      die "unsafe effort"
    fi
    state_add chosen "$prov/$model"
    printf 'provider=%s\n' "$prov"
    printf 'model=%s\n' "$model"
    printf 'thinking=%s\n' "$thinking"
    state_attempt
    exit 0
  done

  rest="$fallback"
  while true; do
    entry="$(trim "${rest%%,*}")"
    if [[ "$rest" == *","* ]]; then
      rest="${rest#*,}"
    else
      rest=""
    fi
    [[ -n "$entry" ]] || die "invalid fallback"
    if [[ "$entry" == "inherit" ]]; then
      [[ "$strength_on" -eq 1 ]] || finish_inherit
    else
      [[ "$entry" == */* ]] || die "invalid fallback: $entry"
      prov="${entry%%/*}"
      model="${entry#*/}"
      check_token "$prov" || die "invalid fallback: $entry"
      check_token "$model" || die "invalid fallback: $entry"
      if is_excluded "$prov/$model"; then
        :
      elif ! strength_ok "$prov/$model"; then
        :
      elif ! in_list "$prov" "$model"; then
        :
      elif is_same_variant "$prov" "$model" || is_blocked "$prov"; then
        :
      elif [[ "$subscription_rate_limit" -eq 1 && "$prov" == "$failed_provider" ]]; then
        :
      else
        if [[ "$other_provider" -eq 0 ]]; then
          load_failed_price
          if price_undecidable "$failed_price"; then
            finish_inherit
          fi
        fi
        if ! facts="$(read_facts "$prov" "$model")"; then
          printf 'quota-fallback: cannot read model facts\n' >&2
          exit 3
        fi
        cand_price="$(printf '%s\n' "$facts" | sed -n '1p')"
        cand_levels="$(printf '%s\n' "$facts" | sed -n '2p')"
        if [[ "$other_provider" -eq 0 ]] && price_undecidable "$cand_price"; then
          :
        elif [[ "$other_provider" -eq 0 ]] && price_too_far "$cand_price" "$failed_price"; then
          :
        else
          thinking="$(round_effort "$effort" "$cand_levels")"
          if [[ -n "$thinking" ]] && ! is_level "$thinking"; then
            die "unsafe effort"
          fi
          state_add chosen "$prov/$model"
          printf 'provider=%s\n' "$prov"
          printf 'model=%s\n' "$model"
          printf 'thinking=%s\n' "$thinking"
          state_attempt
          exit 0
        fi
      fi
    fi
    [[ -n "$rest" ]] || break
  done
  try_inherit
  }

  if [[ "$strength_on" -eq 1 ]]; then
    # Tier 1: the entries in range (or the nearest when none is in range).
    # Then the other entries, one tier per distance to the baseline (nearest
    # first), so subscription first works inside each tier.
    local sr_first="$strength_allowed" sr_d sr_group
    if [[ -n "$strength_allowed" ]]; then
      pass_select || true
    fi
    for sr_d in 0 1; do
      sr_group=""
      while IFS= read -r one; do
        [[ -n "$one" && "$one" != "inherit" ]] || continue
        grep -qxF -- "$one" <<<"$sr_first" && continue
        [[ "$(label_distance "$one")" == "$sr_d" ]] || continue
        sr_group="$sr_group$one"$'\n'
      done < <(printf '%s\n' "$sr_entries" | tr ',' '\n')
      if [[ -n "$sr_group" ]]; then
        strength_allowed="$sr_group"
        pass_select || true
      fi
    done
    # The implicit inherit, once, after every concrete candidate.
    finish_inherit
  fi
  pass_select || true
  finish_inherit
}

cmd_clear() {
  local state_file=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --state)
        [[ $# -ge 2 && -n "$2" ]] || die "--state needs a value"
        state_file="$2"
        shift 2
        ;;
      --state=*)
        state_file="${1#*=}"
        [[ -n "$state_file" ]] || die "--state needs a value"
        shift
        ;;
      *) die "unknown option: $1" ;;
    esac
  done
  [[ -n "$state_file" ]] || die "clear needs --state <file>"
  if [[ -L "$state_file" ]]; then
    die "refusing symlink state: $state_file"
  fi
  if [[ -e "$state_file" && ! -f "$state_file" ]]; then
    die "state is not a file: $state_file"
  fi
  if [[ -f "$state_file" ]]; then
    rm -f -- "$state_file" || die "cannot remove $state_file"
  fi
  echo "state=cleared"
}

cmd="${1:-}"
if [[ $# -gt 0 ]]; then
  shift
fi
case "$cmd" in
  match) cmd_match "$@" ;;
  interrupted) cmd_interrupted "$@" ;;
  select) cmd_select "$@" ;;
  clear) cmd_clear "$@" ;;
  -h | --help | help)
    usage
    exit 0
    ;;
  "")
    usage
    exit 2
    ;;
  *)
    die "unknown command: $cmd"
    ;;
esac
